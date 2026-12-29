import Cash

namespace Program.CashSigned
open LeanSVM

/-- Remaining accounts can repeat a read-only key. Repeating a mutable
context slot fails when the handler first requests remaining accounts. -/
def scan (cursor remaining : Ptr) : SolanaM Ptr := do
  if h : remaining = 0 then
    return cursor
  else
    let next ← AccountView.nextCursor cursor
    let i ← rawLoadU8 next
    -- The writable indices are 2, 3, 6 and 7. They differ in bits zero and two only.
    SolanaM.require ((i &&& 0xfa) != 2) 2040
    scan next (remaining-1)
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

/-- A duplicate marker points to the first account with this key.
For witness slots an index of nine or more points into the witness
list. Earlier indices need a mask because a prefix key may appear
once in the list. The writer check takes precedence over this pass. -/
def unique (cursor remaining seen : Ptr) : SolanaM Ptr := do
  if h : remaining = 0 then
    return if seen == 0 then 0 else 1
  else
    let next ← AccountView.nextCursor cursor
    let i ← rawLoadU8 next
    let mask ← if i == 255 then pure seen else do
      SolanaM.require (i < 9) 6008
      let bit := (1 : UInt64) <<< i.toUInt64
      SolanaM.require ((seen &&& bit) == 0) 6008
      pure (seen ||| bit)
    unique next (remaining-1) mask
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

@[noinline] def witnesses (margin token count : Ptr) : SolanaM Ptr := do
  if count <= 73 then
    let m := AccountView.dataPtr margin
    if (← Cash.flat m (← loadU32 m 150).toUInt64) == 0 then
      return ← unique token (count-9) 0
  return 0

@[noinline] def remaining (margin token count : Ptr) (withdraw : Bool) : SolanaM Ptr := do
  if count != 9 then
    if withdraw then
      let m := AccountView.dataPtr margin
      let slots := (← loadU32 m 150).toUInt64
      SolanaM.require ((← loadU64 m (154 + slots * 96)) == 0) 6042
    let _ ← scan token (count-9)
    if withdraw then return ← witnesses margin token count
  return 0

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 9) Err.notEnoughAccountKeys
  SolanaM.require (count <= 255) 6011
  let (owner,domain,margin,ledger,mint,auth,vault,wallet,token,ix,pid) ← Input.parse9 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  let tag ← loadU64 ix.ptr 0
  let withdraw := tag == 0x22a16d949c4612b7
  Owner.check (withdraw || tag == 0xb6f2e15289c623f2)
  Cash.accounts owner domain margin ledger mint auth vault wallet token pid
  SolanaM.require (ix.len >= 16) Err.invalidInstructionData
  let n ← loadU64 ix.ptr 8
  let extra ← remaining margin token count withdraw
  Cash.move owner domain margin ledger mint auth vault wallet token pid n count withdraw extra

end Program.CashSigned
