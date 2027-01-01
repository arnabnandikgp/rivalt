import LeanSVM.Types

/-! In schema 7 local-unified, no request to reopen an isolated market
can commit. This selector exists only in the recovery IDL. The policy
has no price, collateral, epoch, solvency or operator exception. -/
namespace Program.ResumeIsolatedRule
open LeanSVM

def selector : List UInt8 := [251,244,99,183,191,55,236,46]

/-- Which error is observable for a signed envelope on this standalone
entry? The Rust dispatcher can also reject invalid typed account data
or addresses before control reaches its profile gate. -/
def roles (signed original writable : Bool) : UInt64 :=
  if signed then
    if original then
      if writable then 6000 else 2000
    else 2040
  else Err.missingRequiredSignature

def reason (ix : List UInt8) (count : Nat) (signed original writable : Bool) : UInt64 :=
  if 40 ≤ ix.length then
    if ix.take 8 = selector then
      if 16 ≤ count then roles signed original writable else Err.notEnoughAccountKeys
    else Err.invalidInstructionData
  else Err.invalidInstructionData

theorem nonzero (ix : List UInt8) (count : Nat) (signed original writable : Bool) :
    reason ix count signed original writable ≠ Err.success := by
  unfold reason roles
  repeat' split
  all_goals decide

theorem profile (ix : List UInt8) (count : Nat) (signed original writable : Bool) :
    reason ix count signed original writable = 6000 ↔
      40 ≤ ix.length ∧ ix.take 8 = selector ∧ 16 ≤ count ∧
        signed = true ∧ original = true ∧ writable = true := by
  unfold reason roles
  repeat' split
  all_goals simp_all [Err.invalidInstructionData,Err.notEnoughAccountKeys,
    Err.missingRequiredSignature] <;> omega

end Program.ResumeIsolatedRule
