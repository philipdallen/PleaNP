import Mathlib.Combinatorics.Nullstellensatz

set_option warningAsError true

/-!
# Interpolation on the Boolean cube

The tensor basis interpolates arbitrary Boolean-indexed tables. Its degree is
at most one in each variable, so over an integral domain the interpolant is
unique. This does not assert uniqueness of the degree-two extensions used in
Aaronson–Wigderson algebrization.
-/

namespace PleaNP.Barriers.Algebrization

open MvPolynomial
open scoped Classical

variable {ι F : Type*}

/-- Embed a Boolean vertex as a ring-valued point, coordinate by coordinate. -/
def cubePoint [Zero F] [One F] (x : ι → Bool) (i : ι) : F :=
  if x i then 1 else 0

section TensorBasis
variable [CommRing F] [Fintype ι]

/-- Tensor product of the one-variable indicator polynomials for the bits of `b`. -/
noncomputable def basis (b : ι → Bool) : MvPolynomial ι F :=
  ∏ i, if b i then X i else 1 - X i

/-- On Boolean vertices each basis polynomial is the Kronecker delta. -/
theorem eval_basis (x b : ι → Bool) :
    eval (cubePoint x) (basis (F := F) b) = if b = x then 1 else 0 := by
  rw [basis, eval_prod]
  calc
    _ = ∏ i, (if b i = x i then (1 : F) else 0) := by
      apply Finset.prod_congr rfl
      intro i _
      cases hb : b i <;> cases hx : x i <;> simp [cubePoint, hx]
    _ = _ := by simp only [Fintype.prod_boole, funext_iff]

end TensorBasis

section Interpolation

variable [Fintype ι] [CommRing F]

/-- The tensor-product interpolant of a field- or ring-valued table on the Boolean cube. -/
noncomputable def interpolate (f : (ι → Bool) → F) : MvPolynomial ι F := by
  classical
  exact ∑ b : ι → Bool, C (f b) * basis (F := F) b

/-- The interpolating polynomial has the prescribed values on every Boolean vertex. -/
theorem eval_interpolate (f : (ι → Bool) → F) (x : ι → Bool) :
    eval (cubePoint x) (interpolate f) = f x := by
  classical
  simp [interpolate, map_sum, eval_basis, mul_ite]

end Interpolation

section Degree
variable [Fintype ι] [CommRing F]

/-- Only the factor indexed by `i` can contribute to the degree in `X i`. -/
theorem degreeOf_basis_le (b : ι → Bool) (i : ι) :
    degreeOf i (basis (F := F) b) ≤ 1 := by
  have hX (j : ι) : degreeOf i (X j : MvPolynomial ι F) ≤ if i = j then 1 else 0 := by
    by_cases h : i = j
    · subst j
      simpa using degreeOf_mul_X_self i (1 : MvPolynomial ι F)
    · simp [h, degreeOf_X_of_ne h]
  unfold basis
  refine (degreeOf_prod_le i _ _).trans ?_
  calc
    _ ≤ ∑ j : ι, if i = j then 1 else 0 := by
      refine Finset.sum_le_sum fun j _ => ?_
      split
      · exact hX j
      · exact (degreeOf_sub_le i _ _).trans (max_le (by simp) (hX j))
    _ = 1 := by simp

/-- Finite linear combinations of cube basis polynomials are multilinear. -/
theorem degreeOf_sum_basis_le (s : Finset (ι → Bool)) (f : (ι → Bool) → F) (i : ι) :
    degreeOf i (∑ b ∈ s, C (f b) * basis b) ≤ 1 := by
  refine (degreeOf_sum_le i _ _).trans (Finset.sup_le ?_)
  intro b _
  exact (degreeOf_C_mul_le _ _ _).trans (degreeOf_basis_le b i)

/-- The canonical interpolant has degree at most one in each variable. -/
theorem degreeOf_interpolate_le (f : (ι → Bool) → F) (i : ι) :
    degreeOf i (interpolate f) ≤ 1 :=
  degreeOf_sum_basis_le Finset.univ f i

end Degree

/-- Multilinear polynomials over an integral domain are determined by their evaluations
on Boolean inputs. Neither a lower bound on the field size nor a variable is needed. -/
theorem eq_of_eval_cubePoint_eq [Finite ι] [CommRing F] [IsDomain F]
    {p q : MvPolynomial ι F} (hp : ∀ i, p.degreeOf i ≤ 1) (hq : ∀ i, q.degreeOf i ≤ 1)
    (h : ∀ b : ι → Bool, eval (cubePoint b) p = eval (cubePoint b) q) : p = q := by
  classical
  apply sub_eq_zero.mp
  apply eq_zero_of_eval_zero_at_prod_finset (p - q) (fun _ => ({0, 1} : Finset F))
  · intro i
    have hd := (degreeOf_sub_le i p q).trans (max_le (hp i) (hq i))
    simpa using Nat.lt_succ_of_le hd
  · intro x hx
    let b : ι → Bool := fun i => decide (x i = 1)
    have hb : cubePoint b = x := by
      funext i
      have hi : x i = 0 ∨ x i = 1 := by simpa using hx i
      rcases hi with hi | hi <;> simp [cubePoint, b, hi]
    rw [eval_sub, ← hb, h b, sub_self]

/-- Every Boolean truth table has exactly one multilinear polynomial over an integral domain. -/
theorem existsUnique_interpolate [Fintype ι] [CommRing F] [IsDomain F]
    (f : (ι → Bool) → F) :
    ∃! p : MvPolynomial ι F,
      (∀ i, p.degreeOf i ≤ 1) ∧ ∀ x, eval (cubePoint x) p = f x := by
  refine ⟨interpolate f, ⟨degreeOf_interpolate_le f, eval_interpolate f⟩, ?_⟩
  intro q hq
  exact eq_of_eval_cubePoint_eq hq.1 (degreeOf_interpolate_le f)
    (fun b => (hq.2 b).trans (eval_interpolate f b).symm)

end PleaNP.Barriers.Algebrization
