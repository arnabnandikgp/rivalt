import Release

namespace Program.ReleaseSigned
open LeanSVM

/-- The four writable prefix slots have priority over witness count
and uniqueness, even when the offending alias is the final slot. -/
def scan (cursor remaining : Ptr) : SolanaM Ptr := do
  if h : remaining = 0 then
    return cursor
  else
    let next ← AccountView.nextCursor cursor
    let i ← rawLoadU8 next
    SolanaM.require (i != 2 && i != 3 && i != 5 && i != 6) 2040
    scan next (remaining-1)
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

/-- The remaining keys must be distinct. A single read-only prefix
alias is surplus and will be rejected after the collection attempt. -/
def unique (cursor remaining seen : Ptr) : SolanaM Ptr := do
  if h : remaining = 0 then
    return if seen == 0 then 0 else 1
  else
    let next ← AccountView.nextCursor cursor
    let i ← rawLoadU8 next
    let mask ← if i == 255 then pure seen else do
      SolanaM.require (i < 7) 6008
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

@[noinline] def witnesses (ledger count : Ptr) : SolanaM Ptr := do
  let _ ← scan ledger (count-7)
  SolanaM.require (count <= 71) 6011
  unique ledger (count-7) 0

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 7) Err.notEnoughAccountKeys
  SolanaM.require (count <= 255) 6011
  let (owner,domain,margin,position,layout,rec,ledger,ix,pid) ← Input.parse7 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  Owner.check ((← loadU64 ix.ptr 0) == 0x65a1a8250e4c6bf9)
  Release.accounts owner domain margin position layout rec ledger pid
  SolanaM.require (ix.len >= 16) Err.invalidInstructionData
  let n ← loadU64 ix.ptr 8
  let extra ← witnesses ledger count
  Release.run domain margin position layout rec ledger pid n count extra

end Program.ReleaseSigned
