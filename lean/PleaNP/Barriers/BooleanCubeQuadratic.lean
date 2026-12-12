import Mathlib.Algebra.MvPolynomial.CommRing
import Mathlib.Algebra.Field.Basic

set_option warningAsError true

/-!
# A Boolean cube does not determine a multiquadratic extension

Unlike a multilinear interpolant, a polynomial with coordinate degrees at most
two has freedom away from the cube (Aaronson–Wigderson, §2). Here we control
one such evaluation while keeping the entire Boolean table fixed.
-/

namespace PleaNP.Barriers.Algebrization

open MvPolynomial

variable {ι F : Type*} [Field F]

/-- Add a scalar multiple of a polynomial vanishing on the Boolean cube. -/
noncomputable def quadraticPerturb (p : MvPolynomial ι F) (i : ι) (a : F) :
    MvPolynomial ι F :=
  p + C a * (X i * (X i - 1))

theorem eval_quadraticPerturb (p : MvPolynomial ι F) (i : ι) (a : F) (x : ι → F) :
    eval x (quadraticPerturb p i a) = eval x p + a * (x i * (x i - 1)) := by
  simp [quadraticPerturb]

/-- Agreement needs only the perturbed coordinate, not all coordinates, to be Boolean. -/
theorem eval_quadraticPerturb_of_bit (p : MvPolynomial ι F) (i : ι) (a : F)
    (x : ι → F) (hx : x i = 0 ∨ x i = 1) :
    eval x (quadraticPerturb p i a) = eval x p := by
  rcases hx with h | h <;> simp [eval_quadraticPerturb, h]

/-- The perturbation preserves the coordinatewise degree-two bound. -/
theorem degreeOf_quadraticPerturb_le (p : MvPolynomial ι F) (i : ι) (a : F) (j : ι)
    (hp : p.degreeOf j ≤ 2) : (quadraticPerturb p i a).degreeOf j ≤ 2 := by
  classical
  have hX : (X i : MvPolynomial ι F).degreeOf j ≤ 1 := by
    rw [degreeOf_X]
    split <;> decide
  have hsub : (X i - 1 : MvPolynomial ι F).degreeOf j ≤ 1 :=
    (degreeOf_sub_le j _ _).trans (max_le hX (by simp [degreeOf_one]))
  exact (degreeOf_add_le j _ _).trans (max_le hp ((degreeOf_C_mul_le _ _ _).trans
    ((degreeOf_mul_le j _ _).trans (Nat.add_le_add hX hsub))))

/-- The polynomials are distinct even over the two-element field, where no point
outside the Boolean cube exists. -/
theorem quadraticPerturb_injective (p : MvPolynomial ι F) (i : ι) :
    Function.Injective (quadraticPerturb p i) := by
  have hX : (X i : MvPolynomial ι F) ≠ 1 := by
    intro h
    have he := congrArg (eval (fun _ : ι => (0 : F))) h
    simp at he
  intro a b h
  unfold quadraticPerturb at h
  exact C_injective ι F (mul_right_cancel₀
    (mul_ne_zero (X_ne_zero i) (sub_ne_zero.mpr hX)) (add_left_cancel h))

/-- At a point with a non-Boolean coordinate, the scalar may be chosen to prescribe
any *one* evaluation. No simultaneous control of several queries is asserted. -/
theorem existsUnique_quadraticPerturb_eval (p : MvPolynomial ι F) (i : ι)
    (x : ι → F) (h0 : x i ≠ 0) (h1 : x i ≠ 1) (v : F) :
    ∃! a : F, eval x (quadraticPerturb p i a) = v := by
  have hd := mul_ne_zero h0 (sub_ne_zero.mpr h1)
  refine ⟨(v - eval x p) / (x i * (x i - 1)), ?_, ?_⟩
  · simp only [eval_quadraticPerturb, div_mul_cancel₀ _ hd, add_sub_cancel]
  · intro a ha
    rw [eval_quadraticPerturb, add_comm] at ha
    exact (eq_div_iff hd).mpr (eq_sub_of_add_eq ha)

/-- A second multiquadratic polynomial with the same Boolean table but a different
value at a specified off-cube point. -/
theorem exists_multiquadratic_same_cube_ne_eval (p : MvPolynomial ι F)
    (hp : ∀ j, p.degreeOf j ≤ 2) (i : ι) (x : ι → F) (h0 : x i ≠ 0) (h1 : x i ≠ 1) :
    ∃ q : MvPolynomial ι F, (∀ j, q.degreeOf j ≤ 2) ∧
      (∀ y : ι → F, (∀ j, y j = 0 ∨ y j = 1) → eval y q = eval y p) ∧
      eval x q ≠ eval x p := by
  refine ⟨quadraticPerturb p i 1, fun j => degreeOf_quadraticPerturb_le p i 1 j (hp j),
    fun y hy => eval_quadraticPerturb_of_bit p i 1 y (hy i), ?_⟩
  rw [eval_quadraticPerturb, one_mul]
  simp [h0, sub_ne_zero.mpr h1]

/-- Positive-dimensional, finite-field form of the counterexample. Even the proposed
strict field-size condition does not force uniqueness as a polynomial function. -/
theorem exists_multiquadratic_same_cube_of_card {m : ℕ} {F : Type*} [Field F] [Fintype F]
    (hm : 0 < m) (hF : 2 * m < Fintype.card F)
    (p : MvPolynomial (Fin m) F) (hp : ∀ j, p.degreeOf j ≤ 2) :
    ∃ q : MvPolynomial (Fin m) F, (∀ j, q.degreeOf j ≤ 2) ∧
      (∀ y : Fin m → F, (∀ j, y j = 0 ∨ y j = 1) → eval y q = eval y p) ∧
      ∃ x : Fin m → F, eval x q ≠ eval x p := by
  classical
  have hlt : ({0, 1} : Finset F).card < (Finset.univ : Finset F).card := by
    simp only [Finset.card_pair zero_ne_one, Finset.card_univ]
    omega
  obtain ⟨z, _, hz⟩ := Finset.exists_mem_notMem_of_card_lt_card hlt
  have h : z ≠ 0 ∧ z ≠ 1 := by simpa using hz
  obtain ⟨q, hdeg, hon, hoff⟩ := exists_multiquadratic_same_cube_ne_eval p hp
    ⟨0, hm⟩ (fun _ => z) h.1 h.2
  exact ⟨q, hdeg, hon, _, hoff⟩


end PleaNP.Barriers.Algebrization
