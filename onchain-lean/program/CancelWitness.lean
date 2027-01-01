import ReleaseSigned

namespace Program.CancelWitness
open LeanSVM

/-- Walk from the final fixed slot. Anchor's lazy remaining_accounts
rejects references to the declared mutable margin, record and order
before Accounts::new can inspect the size or the remaining keys. -/
def scan (cursor remaining : Ptr) : SolanaM Unit := do
  if h : remaining = 0 then
    return ()
  else
    let next ← AccountView.nextCursor cursor
    let i ← rawLoadU8 next
    SolanaM.require (i != 4 && i != 5 && i != 6) 2040
    scan next (remaining-1)
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e];rfl))
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le,show (1 : Ptr).toNat = 1 by rfl]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by change 1 ≤ remaining.toNat;omega)

/-- The remaining keys alone must be distinct. The seven-slot release
scanner returns a flag for any surviving reference to the prefix. -/
@[noinline] def witnesses (order count : Ptr) : SolanaM Ptr := do
  scan order (count-7)
  SolanaM.require (count <= 71) 6011
  ReleaseSigned.unique order (count-7) 0

/-- Called after accepting the seven fixed accounts. The data pointer
belongs to the margin. The order pointer is the account cursor. -/
@[inline] def access (height count margin order : Ptr) (packed : Bool) : SolanaM Ptr := do
  SolanaM.require (height == 1) 6025
  let extra ← witnesses order count
  SolanaM.require (!packed || (← loadU8 margin 78) == 0) 6006
  return extra

end Program.CancelWitness
