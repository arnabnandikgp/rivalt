import BudgetOpen

/-! Schema 7 configure_exposure_budget. Only the budget is mutable.
Account constraints run before the complete argument prefix is decoded. -/
namespace Program.BudgetChange
open LeanSVM Owner

@[noinline] def headers (g c m b pid : Ptr) : SolanaM Unit := do
  requireSigner g
  requireNonDup c Err.illegalOwner
  BudgetOpen.record c pid 42 0x288348732b65272d
  let marker ← rawLoadU8 m
  requireNonDup m (if marker == 0 then Err.illegalOwner else Err.invalidAccountData)
  BudgetOpen.record m pid 83 0x9ac6e30037d5bedb
  requireNonDup b 2040
  BudgetOpen.record b pid 76 0x462906f4ce9d4e28
  requireWritable b 2000

@[noinline] def identity (m b pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 0x657275736f707865
  storeU32 buf 72 0x7061635f
  storeU16 buf 76 0
  seed buf 0 (buf+64) 12
  seed buf 16 (AccountView.dataPtr m+42) 4
  seed buf 32 (buf+76) 2
  seed buf 48 (AccountView.dataPtr b+9) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+80)) == 0) Err.invalidSeeds
  requireKeyEq (buf+80) (AccountView.keyPtr b) Err.invalidSeeds

@[noinline] def parents (g c m b pid : Ptr) : SolanaM Unit := do
  BudgetOpen.parents g c m pid
  identity m b pid
  requireKeyEq (AccountView.dataPtr b+10) (AccountView.keyPtr m) 2001
  SolanaM.require ((← loadU8 (AccountView.dataPtr b) 8) == 7) 6004

-- The assigned field at 60 is never rewritten. As in the Borsh exit path,
-- no data bytes are published if a checked increment cannot complete.
@[inline] def save (a cap rev seq : Ptr) (stress : UInt16) : SolanaM Unit := do
  storeU64 a 42 cap
  storeU16 a 50 stress
  storeU64 a 52 (rev+1)
  storeU64 a 68 (seq+1)

@[noinline] def change (a ix : Ptr) : SolanaM Unit := do
  let rev ← loadU64 a 52
  let held ← loadU64 a 60
  let seq ← loadU64 a 68
  let expected ← loadU64 ix 8
  let cap ← loadU64 ix 16
  let stress ← loadU16 ix 24
  SolanaM.require (rev == expected && cap >= held && stress <= 10000) 6011
  SolanaM.require (rev != 0xffffffffffffffff) 6010
  SolanaM.require (seq != 0xffffffffffffffff) 6010
  save a cap rev seq stress

def extra (cursor remaining : Ptr) : SolanaM Unit := do
  if h : remaining = 0 then
    SolanaM.fail 6000
  else
    let next ← AccountView.nextCursor cursor
    SolanaM.require ((← rawLoadU8 next) != 3) 2040
    extra next (remaining-1)
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

def finish (b ix len count : Ptr) : SolanaM Unit := do
  SolanaM.require (len >= 26) Err.invalidInstructionData
  if count == 4 then change (AccountView.dataPtr b) ix
  else
    SolanaM.require (count <= 255) 6000
    extra b (count-4).toUInt8.toUInt64

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let (g,c,m,b,ix,pid) ← Input.parse4 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  SolanaM.require ((← loadU64 ix.ptr 0) == 0xeb209f93c9b7eeeb) Err.invalidInstructionData
  headers g c m b pid
  parents g c m b pid
  finish b ix.ptr ix.len n

end Program.BudgetChange
