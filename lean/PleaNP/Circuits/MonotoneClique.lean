import PleaNP.Circuits.Monotone

set_option warningAsError true

/-!
# Monotone CLIQUE lower-bound target (issue #233)

A graph on `Fin n` has one input bit per unordered pair of distinct vertices.
We represent each pair by its unique increasing orientation and enumerate
those pairs into a `Fin` input type. There are no loop or redundant bits.

For each `m ≥ 2`, the target family asks for a clique of size `m` in a
graph with `m^4` vertices. This growing-parameter regime is covered
asymptotically by the monotone CLIQUE bound of Alon–Boppana (1987),
Theorem 3.9. The polynomial size bound is in the number of vertices:
`C * (m^4)^d`, with one pair of constants for the whole family.

`MonotoneGate` is the project's tree syntax: its size counts repeated
subterms, not gates shared in a DAG. Thus the target is the formula
specialization of the classical circuit bound. No lower-bound proof is
included here. The structural lemmas prove monotonicity and nonconstancy.
There is no expressibility obstruction for these parameters: the monotone
DNF has one conjunction of internal edges for each `m`-vertex subset. Both
connectives have nonempty input lists since `2 ≤ m ≤ m^4`.
-/

namespace PleaNP.Circuits

/-- The increasing representative of an undirected, non-loop edge. -/
abbrev CliqueEdge (n : Nat) := {p : Fin n × Fin n // p.1 < p.2}

/-- The number of input bits in the graph encoding. -/
abbrev cliqueInputCount (n : Nat) : Nat := Fintype.card (CliqueEdge n)

/-- Index the unordered edges in the input type of `MonotoneGate`. -/
noncomputable def cliqueEdgeIndex (n : Nat) : CliqueEdge n ≃ Fin (cliqueInputCount n) :=
  Fintype.equivFin _

/-- There is a set of exactly `k` vertices with every internal edge set. -/
def HasClique {n : Nat} (k : Nat) (x : Fin (cliqueInputCount n) → Bool) : Prop :=
  ∃ s : Finset (Fin n), s.card = k ∧
    ∀ a b, a ∈ s → b ∈ s → ∀ h : a < b, x (cliqueEdgeIndex n ⟨(a, b), h⟩) = true

/-- The Boolean CLIQUE function on graph assignments. -/
noncomputable def clique {n : Nat} (k : Nat) (x : Fin (cliqueInputCount n) → Bool) : Bool :=
  @decide (HasClique (n := n) k x) (Classical.propDecidable _)

/-- Adding graph edges preserves an existing clique. -/
theorem hasClique_mono {n k : Nat} {x y : Fin (cliqueInputCount n) → Bool}
    (hxy : ∀ i, BoolBoolLe (x i) (y i)) (hx : HasClique (n := n) k x) : HasClique (n := n) k y := by
  obtain ⟨s, hs, he⟩ := hx
  refine ⟨s, hs, ?_⟩
  intro a b ha hb hab
  rcases hxy (cliqueEdgeIndex n ⟨(a, b), hab⟩) with hfalse | htrue
  · rw [he a b ha hb hab] at hfalse
    contradiction
  · exact htrue

/-- The complete graph has a clique of every size at most its vertex count. -/
theorem clique_complete {n k : Nat} (hk : k ≤ n) :
    clique (n := n) k (fun _ : Fin (cliqueInputCount n) => true) = true := by
  classical
  have hp : HasClique (n := n) k (fun _ : Fin (cliqueInputCount n) => true) := by
    obtain ⟨s, _, hs⟩ := Finset.exists_subset_card_eq
      (s := (Finset.univ : Finset (Fin n))) (by simpa using hk)
    exact ⟨s, hs, fun _ _ _ _ _ => rfl⟩
  unfold clique
  exact decide_eq_true hp

/-- The edgeless graph has no clique of size at least two. -/
theorem clique_empty {n k : Nat} (hk : 2 ≤ k) :
    clique (n := n) k (fun _ : Fin (cliqueInputCount n) => false) = false := by
  classical
  have hp : ¬ HasClique (n := n) k (fun _ : Fin (cliqueInputCount n) => false) := by
    rintro ⟨s, hs, he⟩
    have hlt : 1 < s.card := by omega
    obtain ⟨a, ha, b, hb, hab⟩ := Finset.one_lt_card.mp hlt
    rcases lt_or_gt_of_ne hab with h | h
    · cases he a b ha hb h
    · cases he b a hb ha h
  unfold clique
  exact decide_eq_false_iff_not.mpr hp

/-- Empty and complete graphs give opposite answers at every size in the target. -/
theorem clique_target_nonconstant {m : Nat} (hm : 2 ≤ m) :
    clique (n := m ^ 4) m (fun _ : Fin (cliqueInputCount (m ^ 4)) => false) ≠
      clique (n := m ^ 4) m (fun _ : Fin (cliqueInputCount (m ^ 4)) => true) := by
  have hpow : m ≤ m ^ 4 := Nat.le_self_pow (Nat.succ_ne_zero 3) m
  simpa only [clique_empty hm, clique_complete hpow] using Bool.false_ne_true

/-- Rung 4 statement target, not a theorem: no family of polynomial-size
monotone formulas computes `m`-CLIQUE on `m^4` vertices for all `m ≥ 2`. -/
def clique_notin_poly_size_monotone : Prop :=
  ¬ ∃ (C d : Nat) (G : ∀ m, 2 ≤ m → MonotoneGate (cliqueInputCount (m ^ 4))),
    ∀ m (hm : 2 ≤ m),
      (G m hm).size ≤ C * (m ^ 4) ^ d ∧ ∀ x, (G m hm).eval x = clique (n := m ^ 4) m x

end PleaNP.Circuits
