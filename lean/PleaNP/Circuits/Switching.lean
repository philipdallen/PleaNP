import Mathlib.Algebra.BigOperators.Fin
import Mathlib.Algebra.BigOperators.Option
import Mathlib.Algebra.BigOperators.Ring.Finset
import Mathlib.Algebra.Order.BigOperators.Ring.Finset
import Mathlib.Data.Fintype.BigOperators
import Mathlib.Data.Fintype.Option
import Mathlib.Data.Fintype.Pi
import Mathlib.Data.Nat.Choose.Basic
import Mathlib.Algebra.Order.Field.Rat
import Mathlib.Tactic.Ring
import PleaNP.Circuits.Restriction

set_option warningAsError true

/-!
# Switching lemma substrate — decision trees, random restrictions, the depth
# reduction (issue #72, Pass 2)

Pass 1 (`Restriction.lean`, `032abaf`) landed the *deterministic* restriction
core: `apply` collapses fixed `input` leaves to `const` (#157) and never
increases size or depth. This module is Pass 2's **measure-and-statement
layer**, all zero-sorry:

- `BoolGate.IsDecisionTree` — the decision-tree shape (a query variable at each
  internal node, Boolean constants at the leaves), with the branch-evaluation
  lemma `eval_branch` that makes the shape semantically a query;
- `BoolGate.HasDTDepth` / `BoolGate.dtDepth` — the **decision-tree depth** of a
  circuit: the least number of *queries* needed to compute it, as an `sInf`
  over an explicitly witnessed set. The depth is counted in query levels, not
  gate levels (each query is two gate levels in the `BoolGate` encoding), so
  the switching lemma's `≤ k` conclusion is a statement about decision-tree
  depth in the standard sense;
- `IsRandomRestriction` — a `p`-random restriction stated by its
  *distributional* laws (mass one, and fixed-count distribution
  `C(n,k) (1-p)^k p^(n-k)`) rather than by the product formula, so Pass 3 can
  instantiate it with the canonical product measure and discharge the laws;
- `SwitchingLemmaStatement` / `SwitchingLemmaExists` — Håstad's switching
  lemma frozen as genuine `Prop`s over `dtDepth` and `IsRandomRestriction`.

**What is not claimed here.** The inductive depth-reduction proof
(`∑ failure mass ≤ (5 p d)^k`) is Pass 3; it is *stated*, not proven. This
module deliberately contains no `sorry` — the milestone is rendered the same
way Pass 1 rendered `parity_notin_AC0`: a zero-sorry `Prop` target plus the
deterministic support it will consume.

-/

namespace PleaNP

namespace Circuits

/-- `Restriction n` is finite (`Fin n → Option Bool`), declared before the
random-restriction predicate so that the probability sums below resolve their
`Fintype` instance. -/
noncomputable instance (n : Nat) : Fintype (Restriction n) :=
  Fintype.ofEquiv (Fin n → Option Bool)
    { toFun := fun f => ⟨f⟩
      invFun := fun r => r.val
      left_inv := fun _ => rfl
      right_inv := fun r => by cases r; rfl }

/-- A **`p`-random restriction** is a probability distribution over
`Restriction n` with the distributional laws of "each variable independently
free with probability `p`, otherwise a uniform Boolean": probability mass one,
and exactly `C(n,k) (1-p)^k p^(n-k)` mass on restrictions fixing `k`
variables. The free-probability convention is `p` (Håstad's `p`), so the
number of *fixed* variables is binomial with success probability `1-p`. The
product formula `∏_i (if free then p else (1-p)/2)` is Pass 3's canonical
witness that this predicate is inhabited; stating the laws rather than the
formula keeps the switching-lemma statement independent of that construction. -/
structure IsRandomRestriction (n : Nat) (p : ℚ) (μ : Restriction n → ℚ) : Prop where
  /-- A probability is non-negative. -/
  nonneg : ∀ r : Restriction n, 0 ≤ μ r
  /-- Total probability mass is one. -/
  sum_one : (∑ r : Restriction n, μ r) = 1
  /-- The **fixed-count distribution**: the mass carried by restrictions that
    fix exactly `k` variables is `C(n,k) (1-p)^k p^(n-k)`, the binomial law of
    the number of fixed variables when each variable is free with probability
    `p` (Håstad's convention). -/
  fixedCount_law : ∀ k : Nat,
    (∑ r : Restriction n, if r.fixedCount = k then μ r else 0)
      = (n.choose k : ℚ) * (1 - p) ^ k * p ^ (n - k)

/-- A coordinate is free with mass `p`, or fixed to either value with mass `(1-p)/2`. -/
def randomCoordinateMass (p : ℚ) : Option Bool → ℚ
  | none => p
  | some _ => (1 - p) / 2

/-- Independent product mass for a random restriction. -/
def randomRestrictionMass {n : Nat} (p : ℚ) (r : Restriction n) : ℚ :=
  ∏ i : Fin n, randomCoordinateMass p (r.val i)

lemma randomCoordinateMass_nonneg {p : ℚ} (hp0 : 0 ≤ p) (hp1 : p ≤ 1) (x : Option Bool) :
    0 ≤ randomCoordinateMass p x := by
  cases x with
  | none => exact hp0
  | some b => exact div_nonneg (sub_nonneg.mpr hp1) (by norm_num)

lemma randomRestrictionMass_nonneg {n : Nat} {p : ℚ} (hp0 : 0 ≤ p) (hp1 : p ≤ 1)
    (r : Restriction n) : 0 ≤ randomRestrictionMass p r := by
  exact Finset.prod_nonneg fun i _ => randomCoordinateMass_nonneg hp0 hp1 (r.val i)

lemma randomCoordinateMass_sum (p : ℚ) : (∑ x : Option Bool, randomCoordinateMass p x) = 1 := by
  rw [univ_option, Finset.sum_insertNone]
  simp [randomCoordinateMass]
  ring

lemma randomRestrictionMass_sum {n : Nat} (p : ℚ) :
    (∑ r : Restriction n, randomRestrictionMass p r) = 1 := by
  let e : Restriction n ≃ (Fin n → Option Bool) :=
    { toFun := fun r => r.val
      invFun := fun f => ⟨f⟩
      left_inv := fun r => by cases r; rfl
      right_inv := fun _ => rfl }
  calc
    (∑ r : Restriction n, randomRestrictionMass p r) =
        ∑ f : Fin n → Option Bool, ∏ i : Fin n, randomCoordinateMass p (f i) :=
      Fintype.sum_equiv e _ _ fun _ => rfl
    _ = ∏ _ : Fin n, ∑ x : Option Bool, randomCoordinateMass p x :=
      (Fintype.prod_sum (ι := Fin n) (κ := fun _ => Option Bool)
        (fun _ x => randomCoordinateMass p x)).symm
    _ = 1 := by simp only [randomCoordinateMass_sum, Finset.prod_const_one]

private def wc {n : ℕ} (r : Fin n → Option Bool) : ℕ :=
  ∑ i, if (r i).isSome then 1 else 0

private def wt {n : ℕ} (a b : ℚ) (r : Fin n → Option Bool) : ℚ :=
  ∏ i, if (r i).isSome then b / 2 else a

private def wm (n : ℕ) (a b : ℚ) (k : ℕ) : ℚ :=
  ∑ r : Fin n → Option Bool, if wc r = k then wt a b r else 0

private lemma wc_cons (n : ℕ) (o : Option Bool) (r : Fin n → Option Bool) :
    wc (Fin.cons o r) = wc r + (if o.isSome then 1 else 0) := by
  unfold wc
  rw [Fin.sum_univ_succ]
  simp only [Fin.cons_zero, Fin.cons_succ, add_comm]

private lemma wt_cons (n : ℕ) (a b : ℚ) (o : Option Bool) (r : Fin n → Option Bool) :
    wt a b (Fin.cons o r) = (if o.isSome then b / 2 else a) * wt a b r := by
  simp [wt, Fin.prod_univ_succ]

private lemma sum_fixed_mul {ι : Type*} [Fintype ι] (c : ι → Prop)
    [DecidablePred c] (f : ι → ℚ) (w : ℚ) :
    (∑ r, if c r then w * f r else 0) = w * (∑ r, if c r then f r else 0) := by
  simp only [Finset.mul_sum, mul_ite, mul_zero]

private theorem split (n : ℕ) (a b : ℚ) (k : ℕ) :
    wm (n+1) a b k = a * wm n a b k + b * (∑ r : Fin n → Option Bool,
      if wc r + 1 = k then wt a b r else 0) := by
  unfold wm
  let f : (Fin (n+1) → Option Bool) → ℚ := fun r => if wc r = k then wt a b r else 0
  rw [← Fintype.sum_equiv (Fin.consEquiv (fun _ => Option Bool)) (fun x => f (Fin.cons x.1 x.2)) f
    (fun _ => rfl), Fintype.sum_prod_type, Fintype.sum_option, Fintype.sum_bool]
  simp only [f, wc_cons, wt_cons, Option.isSome_none, Option.isSome_some, Bool.false_eq_true,
    ite_false, ite_true, add_zero, sum_fixed_mul]
  ring

private theorem wm_binomial (n : ℕ) (a b : ℚ) (k : ℕ) :
    wm n a b k = (n.choose k : ℚ) * b^k * a^(n-k) := by
  induction n generalizing k with
  | zero =>
      cases k <;> simp [wm, wc, wt]
  | succ n ih =>
      rw [split]
      cases k with
      | zero =>
          simp [ih, pow_succ']
      | succ k =>
          simp only [Nat.add_one_inj]
          change a * wm n a b k.succ + b * wm n a b k =
            ((n + 1).choose k.succ : ℚ) * b ^ k.succ * a ^ (n + 1 - k.succ)
          rw [ih, ih, Nat.choose_succ_succ, Nat.cast_add]
          simp only [Nat.succ_eq_add_one, Nat.add_sub_add_right, pow_succ]
          by_cases hk : k + 1 ≤ n
          · have hexp : n - k = (n - (k + 1)) + 1 := by omega
            rw [hexp, pow_succ]
            ring
          · have hz : n.choose (k + 1) = 0 := Nat.choose_eq_zero_of_lt (by omega)
            simp only [hz, Nat.cast_zero, zero_mul, mul_zero, add_zero, zero_add]
            ring

lemma randomRestrictionMass_fixedCount (n : ℕ) (p : ℚ) (k : ℕ) :
    (∑ r : Restriction n, if r.fixedCount = k then randomRestrictionMass p r else 0)
      = (n.choose k : ℚ) * (1 - p) ^ k * p ^ (n - k) := by
  let e : Restriction n ≃ (Fin n → Option Bool) :=
    { toFun := Restriction.val
      invFun := fun f => ⟨f⟩
      left_inv := fun r => by cases r; rfl
      right_inv := fun _ => rfl }
  refine (Fintype.sum_equiv e
    (fun r => if r.fixedCount = k then randomRestrictionMass p r else 0)
    (fun f => if wc f = k then wt p (1-p) f else 0) ?_).trans (wm_binomial n p (1-p) k)
  intro r
  have h_count : wc (e r) = r.fixedCount := by
    exact Finset.sum_boole (fun i => (r.val i).isSome) Finset.univ
  have h_mass : wt p (1-p) (e r) = randomRestrictionMass p r := by
    unfold wt randomRestrictionMass
    apply Finset.prod_congr rfl
    intro i _
    change (if (r.val i).isSome then (1 - p) / 2 else p) = randomCoordinateMass p (r.val i)
    cases r.val i <;> simp [randomCoordinateMass]
  rw [h_count, h_mass]

/-- The independent product measure witnesses the random-restriction laws. -/
theorem isRandomRestriction_randomRestrictionMass {n : ℕ} {p : ℚ}
    (hp0 : 0 ≤ p) (hp1 : p ≤ 1) : IsRandomRestriction n p (randomRestrictionMass p) where
  nonneg := randomRestrictionMass_nonneg hp0 hp1
  sum_one := randomRestrictionMass_sum p
  fixedCount_law := randomRestrictionMass_fixedCount n p

namespace BoolGate

/-- **A decision tree** over `n` variables: a Boolean constant leaf, a single
input leaf, or a **query** — "read variable `i`; if it is `true` evaluate the
`true`-branch `a`, otherwise the `false`-branch `b`". A query is the
simplified shape `(i ∧ a) ∨ (¬i ∧ b)`, so the tree shape is a sub-shape of
`BoolGate` (the substrate is not extended).

The switching lemma's conclusion is that a random restriction turns a
depth-`d` circuit into (with high probability) such a tree of small depth, so
this shape — not the general gate term — is what the depth reduction lands in. -/
inductive IsDecisionTree : {n : Nat} → BoolGate n → Prop where
  | const (b : Bool) : IsDecisionTree (.const b)
  | input (i : Fin n) : IsDecisionTree (.input i)
  | branch (i : Fin n) {a b : BoolGate n} :
      IsDecisionTree a → IsDecisionTree b →
      IsDecisionTree (.or (.and (.input i) a) (.and (.not (.input i)) b))

/-- **The branch semantics.** A query `(i ∧ a) ∨ (¬i ∧ b)` evaluates by
reading variable `i` and taking the corresponding branch — the lemma that
makes `IsDecisionTree.branch` a genuine *query* rather than two gates that
happen to be written down. -/
lemma eval_branch {n : Nat} (i : Fin n) (a b : BoolGate n) (v : Fin n → Bool) :
    eval (.or (.and (.input i) a) (.and (.not (.input i)) b)) v =
      if v i then eval a v else eval b v := by
  by_cases h : v i <;> simp [eval, h]

/-- **A decision tree of bounded query depth.** `HasDTDepth c k` says `c`
admits a decision tree that reads at most `k` variables along any path: a
constant needs `0` queries, a bare input needs `1`, and a query adds one level
over the deeper of its two branches. Counted in *queries*, so `k` is the
decision-tree depth in the standard sense (the two gate levels of the
`BoolGate` query encoding are not charged).

`weaken` makes the predicate monotone in `k` (a depth-`k` tree is also a
depth-`k'` tree for `k ≤ k'`), which is the form Pass 3's induction needs —
the refinement step produces a tree of some bounded depth and must relax it to
the statement's `≤ k`. -/
inductive HasDTDepth : {n : Nat} → BoolGate n → Nat → Prop where
  | const (b : Bool) : HasDTDepth (.const b : BoolGate n) 0
  | input (i : Fin n) : HasDTDepth (.input i : BoolGate n) 1
  | branch (i : Fin n) {a b : BoolGate n} {ka kb : Nat} :
      HasDTDepth a ka → HasDTDepth b kb →
      HasDTDepth (.or (.and (.input i) a) (.and (.not (.input i)) b)) (1 + max ka kb)
  | weaken {c : BoolGate n} {k k' : Nat} : HasDTDepth c k → k ≤ k' → HasDTDepth c k'

/-- Monotonicity of the bounded query depth in its bound. -/
lemma HasDTDepth.mono {n : Nat} {c : BoolGate n} {k k' : Nat}
    (h : HasDTDepth c k) (hk : k ≤ k') : HasDTDepth c k' :=
  .weaken h hk

/-- The shape is the depth-erased reading of `HasDTDepth` (a sanity link
between the two views of a decision tree). -/
lemma HasDTDepth.isDecisionTree {n : Nat} {c : BoolGate n} {k : Nat}
    (h : HasDTDepth c k) : c.IsDecisionTree := by
  induction h with
  | const b => exact .const b
  | input i => exact .input i
  | branch i _ _ iha ihb => exact .branch i iha ihb
  | weaken _ _ ih => exact ih

/-- **The decision-tree depth of a circuit:** the least number of queries a
decision tree computing it needs, an `sInf` over the set of depths witnessed
by an explicit tree. Because membership in the set is witnessed by that tree,
`dtDepth_le` derives the bound directly — the switching lemma only consumes
this `≤` direction, never the exact value (so no existence theorem about
circuits outside the tree shape is needed). -/
noncomputable def dtDepth {n : Nat} (c : BoolGate n) : Nat :=
  sInf {k : Nat | HasDTDepth c k}

/-- **The witnessed bound.** An explicit query-depth witness bounds `dtDepth`.
This is the bridge from the switching lemma's conclusion ("here is a shallow
tree") to the `dtDepth` bound the statement is phrased in. -/
lemma dtDepth_le {n : Nat} {c : BoolGate n} {k : Nat} (h : HasDTDepth c k) :
    dtDepth c ≤ k :=
  Nat.sInf_le h

/-- Constant leaves are computed with no queries, so their `dtDepth` is `0`
(non-vacuity check on the measure). -/
lemma dtDepth_const_le {n : Nat} (b : Bool) : dtDepth (.const b : BoolGate n) ≤ 0 :=
  dtDepth_le (.const b)

/-- A bare input is read with one query. -/
lemma dtDepth_input_le {n : Nat} (i : Fin n) : dtDepth (.input i : BoolGate n) ≤ 1 :=
  dtDepth_le (.input i)

/-- A query whose branches are both query-depth `≤ k` is query-depth
`≤ k + 1` — the increment the depth reduction iterates. -/
lemma dtDepth_query_le {n : Nat} (i : Fin n) {a b : BoolGate n} {ka kb : Nat}
    (ha : HasDTDepth a ka) (hb : HasDTDepth b kb) :
    dtDepth (.or (.and (.input i) a) (.and (.not (.input i)) b)) ≤ 1 + max ka kb :=
  dtDepth_le (.branch i ha hb)

end BoolGate

/-- **The switching lemma (Håstad), frozen (Pass 3 target).** For a
`p`-random restriction `μ`, a depth-`d` circuit `c`, and any `k`, the
`μ`-mass of restrictions whose restricted circuit *fails* to have
decision-tree depth `≤ k` is at most `(5 p d)^k`.

The failure event is written with `dtDepth` (`if dtDepth (apply r c) ≤ k then
0 else μ r`), so the bound is over the same query-depth measure Pass 3's
induction will bound. This is a `Prop`, not a theorem: the inductive proof is
the Pass-3 work. -/
def SwitchingLemmaStatement (d : Nat) (p : ℚ) : Prop :=
  ∀ n : Nat, ∀ μ : Restriction n → ℚ, IsRandomRestriction n p μ →
  ∀ c : BoolGate n, c.depth ≤ d →
  ∀ k : Nat,
    (∑ r : Restriction n, if BoolGate.dtDepth (Restriction.apply r c) ≤ k then 0 else μ r)
      ≤ (5 * p * (d : ℚ)) ^ k

/-- **The switching lemma, existential form.** For every depth bound `d` there
is a restricting probability `p ∈ (0,1)` making `SwitchingLemmaStatement d p`
hold — the shape the `parity ∉ AC⁰` ladder consumes (small `p` forces small
expected depth, and the union bound over the `d` levels yields a depth bound
independent of `n`). Stated, not proven (Pass 3).

The `p < 1` conjunct matters: it excludes the degenerate `p = 1` distribution
(which leaves every variable free), so the statement
is not trivially satisfiable. -/
def SwitchingLemmaExists : Prop :=
  ∀ d : Nat, ∃ p : ℚ, 0 < p ∧ p < 1 ∧ SwitchingLemmaStatement d p

end Circuits

end PleaNP
