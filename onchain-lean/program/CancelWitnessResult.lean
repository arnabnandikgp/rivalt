import CancelWitnessKeys

namespace Program.CancelWitnessResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankCashAliases (First)
open BankReleaseKeys (Prefix Distinct)
open BankReleaseWire (Fits)
open CancelWitnessKeys (Away)
open CancelGateInput (slots rows headers)
open AccountView (dataPtr)
open scoped Classical
variable {s t : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {e : Governance.Env}

/-- Exact first refusal, or the surplus flag, in terms of the message
keys. Distinct compares pairs only in the remaining list. -/
noncomputable def result (keys : Nat → Key) (n depth : Nat) (packed : Bool) (ma : Raw)
    (t : SvmState) : SvmStep Ptr :=
  if depth ≠ 1 then .err 6025 t
  else if Away keys n then
    if n ≤ 71 then
      if Distinct keys n then
        if packed = true → byte ma 78 = 0 then
          .ok (if BankAlias.Distinct keys n then 0 else 1) t
        else .err 6006 t
      else .err 6008 t
    else .err 6011 t
  else .err 2040 t

theorem ordered (h : CancelGateRaw.Runtime s p xs len e)
    (pre : headers p len xs s = .ok () t)
    (first : First xs keys) (canon : BankAlias.Canonical xs keys) (fit : Fits xs)
    (height : Ptr) (packed : Bool) :
    CancelWitness.access height (UInt64.ofNat xs.length) (dataPtr (slots p xs len).ma)
        (slots p xs len).order packed t =
      result keys xs.length height.toNat packed (rows s p xs).ma t := by
  have fixed := CancelGateRaw.fixed h fit.1
  have req := (fixed.iff.mp ⟨_,pre⟩).1
  have orig : Prefix xs := CancelGateShape.original req.2
  rw [CancelWitnessGate.ordered h req (fixed.frame _ pre),CancelWitnessAccess.result,result]
  simp only [CancelWitnessKeys.writers first canon fit orig,
    BankReleaseKeys.keysMatch first canon fit,CancelWitnessKeys.extra first canon fit orig]

/-- A surviving alias must point into the signer, domain, market or
layout. No pair of remaining accounts can share that key. -/
theorem surplus (first : First xs keys) (canon : BankAlias.Canonical xs keys)
    (fit : Fits xs) (pre : Prefix xs) (free : CancelWitnessTail.Clean xs)
    (fresh : BankReleaseTail.Fresh xs) (flag : BankReleaseTail.flag xs = 1) :
    ∃ i, 7 ≤ i ∧ i < xs.length ∧ ∃ j, j < 4 ∧ keys i = keys j ∧
      ∀ k, 7 ≤ k → k < xs.length → keys k = keys j → k = i := by
  have away := (CancelWitnessKeys.writers first canon fit pre).mp free
  have distinct := (BankReleaseKeys.keysMatch first canon fit).mp fresh
  apply Classical.byContradiction
  intro no
  have all : BankAlias.Distinct keys xs.length := by
    intro i hi j lt eq
    by_cases early : i < 7
    · have dup := (canon.repeated i hi).mpr ⟨j,lt,eq⟩
      rw [pre _ early] at dup
      contradiction
    have lo : 7 ≤ i := by omega
    have fixed : j < 7 := Nat.lt_of_not_ge (fun ge => distinct _ hi _ ge lt eq)
    have small : j < 4 := by
      apply Nat.lt_of_not_ge
      intro ge
      exact away i lo hi j (by unfold CancelWitnessScan.Writes;omega) eq.symm
    apply no
    refine ⟨i,lo,hi,j,small,eq.symm,?_⟩
    intro k ge hk same
    have low : ¬ k < i := fun before => distinct i hi k ge before (same.trans eq)
    have high : ¬ i < k := fun before => distinct k hk i lo before (same.trans eq).symm
    omega
  rw [CancelWitnessKeys.extra first canon fit pre,ite_eq_left all] at flag
  contradiction

end Program.CancelWitnessResult
