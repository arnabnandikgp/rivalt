import BackstopExit
import LaneEndPay
import CancelKeeperRow

/-! The local unified release path. The exposure budget is the sixth fixed
account and the cursor for every witness search. It is never the position. -/
namespace Program.BackstopRelease
open LeanSVM Owner
open AccountView (dataPtr keyPtr nextCursor)

@[noinline] def headers (o m c p r b pid : Ptr) : SolanaM Unit := do
  requireNonDup m 2040
  BackstopExit.headers o m c pid
  requireWritable m 2000
  requireNonDup p 2040
  BackstopExit.record p pid 157 0x3e53b672c047a967
  requireWritable p 2000
  requireNonDup r (if (← rawLoadU8 r) == 0 then Err.illegalOwner else 2040)
  BackstopExit.record r pid 124 0xa82d6fe0ceb6c985
  requireNonDup b 2040
  BackstopExit.record b pid 76 0x462906f4ce9d4e28
  requireWritable b 2000

@[noinline] def positionKey (m c p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 120
  storeU64 buf 80 0x6f7369
  seed buf 0 (buf+80) 3
  seed buf 16 (keyPtr m) 32
  seed buf 32 (dataPtr c+74) 4
  seed buf 48 (buf+83) 2
  seed buf 64 (dataPtr p+9) 1
  SolanaM.require ((← createProgramAddress buf 5 pid (buf+88)) == 0) Err.invalidSeeds
  requireKeyEq (buf+88) (keyPtr p) Err.invalidSeeds

@[noinline] def recordKey (p r pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x63657865
  seed buf 0 (buf+48) 4
  seed buf 16 (keyPtr p) 32
  seed buf 32 (dataPtr r+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (keyPtr r) Err.invalidSeeds

@[noinline] def budgetKey (c b pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 0x657275736f707865
  storeU64 buf 72 0x7061635f
  seed buf 0 (buf+64) 12
  seed buf 16 (dataPtr c+74) 4
  seed buf 32 (buf+76) 2
  seed buf 48 (dataPtr b+9) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+80)) == 0) Err.invalidSeeds
  requireKeyEq (buf+80) (keyPtr b) Err.invalidSeeds

def linked (m c p : Ptr) : SolanaM Unit := do
  let a := dataPtr p
  requireKeyEq (a+10) (keyPtr m) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 44) == 0 &&
    (← loadU32 a 53) == (← loadU32 (dataPtr c) 74) && (← loadU16 a 42) == 0) 6005

def membership (m c p r : Ptr) : SolanaM Unit := do
  let a := dataPtr r
  requireKeyEq (a+10) (keyPtr p) 6023
  requireKeyEq (a+42) (dataPtr m+10) 6023
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 74) == 0 &&
    (← loadU32 a 75) == (← loadU32 (dataPtr c) 74) && (← loadU8 a 81) == 0) 6023

@[noinline] def authorize (o m c p r b pid : Ptr) : SolanaM Unit := do
  BackstopExit.authorize o m c pid
  requireKeyEq (dataPtr c+42) (keyPtr p) 2001
  positionKey m c p pid
  linked m c p
  recordKey p r pid
  membership m c p r
  budgetKey c b pid
  SolanaM.require ((← loadU8 (dataPtr b) 8) == 7) 6004

/-- Reject a live or malformed leg. A zero fraction skips the
additional Slot.clear() check in release_fraction. -/
@[noinline] def eligible (c a now : Ptr) : SolanaM Unit := do
  let exit ← loadU64 c 110
  SolanaM.require (exit != 0 && exit < 0x8000000000000000 && now >= exit) 6038
  let q ← loadU64 a 57
  CancelKeeperRow.position (a+53) (PlacementPortfolio.size q) (q >= 0x8000000000000000)
  let lots ← loadU64 c 86
  let held ← loadU64 a 137
  SolanaM.require (lots <= 100000000 && held <= 1000000000000000) 6010
  SolanaM.require (now < 0x8000000000000000 && q == 0 && (← Wide.zero (a+97)) &&
    (← Wide.zero (a+113)) && lots == 0 && held == 0 &&
    ((← loadU64 a 149) == 0 || (← loadU32 a 145) == 0)) 6012

@[noinline] def clock (c a : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 40
  check ((← getClock buf) == 0)
  eligible c a (← loadU64 buf 32)

/-- A successful release consumes exactly zero, one or three original
witnesses. Mutable fixed aliases and extra repeated witnesses have
distinct framework errors. -/
@[noinline] def originals (cursor n : Ptr) : SolanaM Unit := do
  if h : n = 0 then
    return ()
  else
    let a ← nextCursor cursor
    let i ← rawLoadU8 a
    SolanaM.require (i != 1 && i != 2 && i != 3 && i != 5) 2040
    SolanaM.require (i == ABI.nonDupMarker) (if i == 0 || i == 4 then 6028 else 6008)
    originals a (n-1)
termination_by n.toNat
decreasing_by
  have hz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e];rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (n - 1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le,one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one];omega)

@[noinline] def fraction (m p b n pid : Ptr) : SolanaM Unit := do
  let a := dataPtr m
  let ip := dataPtr p
  let f ← loadU64 ip 149
  if f == 0 then
    SolanaM.require (n == 0) 6028
    return ()
  SolanaM.require ((← loadU16 a 80) == 0) 6012
  let r ← inputAddr (← LaneEndResidual.residual b n a pid) 100
  let prior ← loadU64 r 76
  SolanaM.require ((← loadU64 r 84) == 0 && prior < 1000000000000) 6013
  let low := f % 1000000000000 + prior
  let atoms := f / 1000000000000 + low / 1000000000000
  if atoms > 0 then
    let l ← inputAddr (← LaneEndResidual.ledger b n a pid) 76
    LaneEndPay.credit a l atoms
  bump r 92
  storeU64 r 76 (low % 1000000000000)
  storeU64 ip 149 0
  SolanaM.require (n == (if atoms == 0 then 1 else 3)) 6028
  LaneEndPay.logRelease m p r f prior atoms

@[noinline] def close (m c a b : Ptr) : SolanaM Unit := do
  let assigned ← loadU64 b 60
  let lots ← loadU64 c 78
  SolanaM.require (lots <= assigned) 6010
  storeU64 b 60 (assigned-lots)
  bump b 68
  storeU8 c 118 0
  bump c 119
  let children ← loadU16 m 99
  SolanaM.require (children > 0) 6010
  storeU16 m 99 (children-1)
  bump m 101
  storeU8 a 44 1
  bump a 129

def finish (m c p b : Ptr) : SolanaM Unit := do
  let amount ← loadU64 (dataPtr p) 45
  if amount > 0 then move (dataPtr p+45) (dataPtr m+83) amount
  close (dataPtr m) (dataPtr c) (dataPtr p) (dataPtr b)
  if amount > 0 then emit m p m amount 2
  BackstopExit.emit (dataPtr m) (dataPtr c) (keyPtr c)

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (o,m,c,p,r,b,ix,pid) ← Input.parse6 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  SolanaM.require ((← loadU64 ix.ptr 0) == 0x3aaf29e659f85744) Err.invalidInstructionData
  headers o m c p r b pid
  authorize o m c p r b pid
  let n := count-6
  SolanaM.require (n <= 64) 6011
  originals b n
  clock (dataPtr c) (dataPtr p)
  fraction m p b n pid
  finish m c p b

end Program.BackstopRelease
