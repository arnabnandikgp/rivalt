import LaneStart
import ReleaseSigned

namespace Program.LaneCashGuard
open LeanSVM Owner


@[noinline] def budget (acc lane pid : Ptr) : SolanaM Unit := do
  FirmPublish.header acc pid 76 0x462906f4ce9d4e28
  let a := AccountView.dataPtr acc
  let buf ← stackAlloc 112
  storeU64 buf 64 0x657275736f707865
  storeU64 buf 72 0x7061635f
  seed buf 0 (buf+64) 12
  seed buf 16 (AccountView.dataPtr lane+42) 4
  seed buf 32 (buf+76) 2
  seed buf 48 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+80)) == 0) Err.invalidSeeds
  requireKeyEq (buf+80) (AccountView.keyPtr acc) Err.invalidSeeds
  SolanaM.require ((← loadU8 a 8) == 7) 6004


@[noinline] def clearLeg (p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 p 4) == 0 && (← loadU64 p 12) == 0 &&
    (← loadU64 p 20) == 0 && (← loadU64 p 28) == 0 && (← loadU64 p 36) == 0 &&
    (← loadU64 p 44) == 0 && (← loadU64 p 52) == 0 && (← loadU64 p 60) == 0 &&
    (← loadU64 p 68) == 0 && (← loadU64 p 84) == 0 && (← loadU32 p 92) == 0) 6014

@[noinline] def block (start n i : UInt64) : SolanaM Unit := do
  if n <= i then return ()
  clearLeg start
  if n <= i + 1 then return ()
  clearLeg (start + 96)
  if n <= i + 2 then return ()
  clearLeg (start + 192)
  if n <= i + 3 then return ()
  clearLeg (start + 288)

@[noinline] def checkRoot (m : Ptr) : SolanaM Unit := do
  let n := (← loadU32 m 150).toUInt64
  check (n <= 16)
  SolanaM.require ((← loadU64 m 91) == 0 && (← loadU64 m (154 + 96*n)) == 0) 6014
  block (m + 154) n 0
  block (m + 538) n 4
  block (m + 922) n 8
  block (m + 1306) n 12

@[inline] def accounts (o d reg ma lane pos b layout rec pid : Ptr) : SolanaM Unit := do
  requireSigner o
  requireNonDup d 2040
  requireNonDup ma 2040
  requireNonDup lane 2040
  requireNonDup pos 2040
  requireNonDup rec 2040
  requireKeyEq (AccountView.ownerPtr d) pid Err.illegalOwner
  Create.domainRecord d pid
  LaneEndAccess.registration o reg ma pid
  requireKeyEq (AccountView.dataPtr reg+14) (AccountView.keyPtr d) 2001
  MakerExit.margin o reg ma pid
  let m := AccountView.dataPtr ma
  SolanaM.require ((← loadU8 m 78) == 0 && (← loadU16 m 80) == 0) 6014
  checkRoot m
  LaneEndAccess.lane reg lane pos pid
  SolanaM.require ((← loadU8 (AccountView.dataPtr lane) 190) == 1) 6014
  LaneEndAccess.position ma lane pos pid
  SolanaM.require ((← loadU16 (AccountView.dataPtr pos) 42) == 0) 6014
  budget b lane pid
  requireNonDup layout 2040
  requireKeyEq (AccountView.ownerPtr layout) pid Err.illegalOwner
  requireWritable rec 2000
  requireKeyEq (AccountView.ownerPtr rec) pid Err.illegalOwner
  Release.records pos layout rec d pid

def scan (cursor remaining : Ptr) : SolanaM Ptr := do
  if h : remaining = 0 then
    return cursor
  else
    let next ← AccountView.nextCursor cursor
    let i ← rawLoadU8 next
    SolanaM.require (i != 3 && i != 4 && i != 5 && i != 8) 2040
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

@[noinline] def witnesses (rec count : Ptr) : SolanaM Ptr := do
  let _ ← scan rec (count-9)
  SolanaM.require (count <= 73) 6011
  unique rec (count-9) 0

end Program.LaneCashGuard
