import PleaNP.Barriers.BooleanCubeInterpolation
import PleaNP.Barriers.BooleanCubeQuadratic
import Mathlib.Algebra.Field.ZMod
import Mathlib.Algebra.BigOperators.Fin

set_option warningAsError true

/-! Boundary and off-cube tests for the actual tensor-product interpolant. -/

namespace PleaNP.Barriers.Algebrization.Tests

open MvPolynomial

-- Enumerate the head bit without evaluating any noncomputable Fintype instance.
private theorem sum_bits_succ {n : ℕ} {R : Type*} [AddCommMonoid R]
    [inst : Fintype (Fin (n + 1) → Bool)]
    (f : (Fin (n + 1) → Bool) → R) :
    ∑ b, f b = (∑ b : Fin n → Bool, f (Fin.cons true b)) +
      ∑ b : Fin n → Bool, f (Fin.cons false b) := by
  have hi : inst = Pi.instFintype := Subsingleton.elim _ _
  subst inst
  rw [← (Fin.consEquiv (fun _ : Fin (n + 1) => Bool)).sum_comp f,
    Fintype.sum_prod_type, Fintype.sum_bool]
  rfl

-- An empty set of coordinates still gives one vertex, not an empty sum.
example (R : Type*) [CommRing R] (a : R) :
    interpolate (fun _ : Fin 0 → Bool => a) = C a := by
  simp [interpolate, basis]

-- No room for a larger-field assumption in the uniqueness statement.
example (f : (Fin 3 → Bool) → ZMod 2) :
    ∃! p : MvPolynomial (Fin 3) (ZMod 2),
      (∀ i, p.degreeOf i ≤ 1) ∧ ∀ x, eval (cubePoint x) p = f x :=
  existsUnique_interpolate f

-- The interpolant of NOT is 1 - X, so 2 maps to -1 = 2 in F₃.
example : eval ![2] (interpolate (fun b : Fin 1 → Bool => if b 0 then 0 else (1 : ZMod 3))) = 2 := by
  simp only [interpolate, sum_bits_succ, Fintype.sum_unique]
  simp [basis]
  decide

-- A non-Boolean and asymmetric table with polynomial 2 + x - y - 2xy.
private def table (b : Fin 2 → Bool) : ZMod 5 :=
  if b 0 then (if b 1 then 0 else 3) else (if b 1 then 1 else 2)

example : eval ![2, 3] (interpolate table) = 4 ∧ eval ![3, 2] (interpolate table) = 1 := by
  simp only [interpolate, sum_bits_succ, Fintype.sum_unique]
  simp [basis, Fin.prod_univ_two, table]
  decide

-- The three-bit parity polynomial has a nonzero cubic term over F₇.
private def parity (b : Fin 3 → Bool) : ZMod 7 :=
  if (b 0 ^^ b 1 ^^ b 2) then 1 else 0

example : eval ![2, 3, 4] (interpolate parity) = 4 := by
  simp only [interpolate, sum_bits_succ, Fintype.sum_unique]
  have h₂ (a : Bool) (t : Fin 2 → Bool) :
      Fin.cons (α := fun _ : Fin 3 => Bool) a t 2 = t 1 := rfl
  simp [basis, Fin.prod_univ_three, parity, h₂]
  decide

-- The degree-one restriction matters: a quadratic can vanish at both bits
-- while disagreeing with the zero polynomial away from the cube.
example : ∃ q : MvPolynomial (Fin 1) (ZMod 3),
    q.degreeOf 0 ≤ 2 ∧ (∀ x, eval (cubePoint x) q = 0) ∧ eval ![2] q = 2 := by
  refine ⟨X 0 * (X 0 - 1), ?_, ?_, ?_⟩
  · refine (degreeOf_mul_le _ _ _).trans ?_
    have h := degreeOf_sub_le (0 : Fin 1) (X 0) (1 : MvPolynomial (Fin 1) (ZMod 3))
    simpa using Nat.add_le_add_left h 1
  · intro x
    cases h : x 0 <;> simp [cubePoint, h]
  · simp
    decide

/-- The field-size bound in the AZ1 design does not restore degree-two uniqueness. -/
private theorem witness_F3 :
    2 * 1 < Fintype.card (ZMod 3) ∧
      ∃ q : MvPolynomial (Fin 1) (ZMod 3), (∀ j, q.degreeOf j ≤ 2) ∧
        (∀ y : Fin 1 → ZMod 3, (∀ j, y j = 0 ∨ y j = 1) → eval y q = 0) ∧
        eval (fun _ => 2) q ≠ 0 := by
  constructor
  · rw [ZMod.card]; decide
  · simpa only [map_zero] using exists_multiquadratic_same_cube_ne_eval
      (0 : MvPolynomial (Fin 1) (ZMod 3)) (fun _ => by simp)
      0 (fun _ => 2) (by decide) (by decide)

/-- In contrast, over F₂ the perturbed formal polynomial differs even though it is
pointwise equal as a function. -/
private theorem witness_F2 :
    quadraticPerturb (0 : MvPolynomial (Fin 1) (ZMod 2)) 0 1 ≠ 0 ∧
    ∀ y : Fin 1 → ZMod 2, eval y (quadraticPerturb (0 : MvPolynomial (Fin 1) (ZMod 2)) 0 1) = 0 := by
  constructor
  · have h := (quadraticPerturb_injective (0 : MvPolynomial (Fin 1) (ZMod 2)) 0).ne one_ne_zero
    simpa [quadraticPerturb] using h
  · intro y
    have hb : ∀ a : ZMod 2, a = 0 ∨ a = 1 := by decide
    rw [eval_quadraticPerturb_of_bit _ _ _ _ (hb _), map_zero]

end PleaNP.Barriers.Algebrization.Tests
