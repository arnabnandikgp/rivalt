import CrossDeficitPolicy

/-! Staged per-market changes. A fresh hold on a normal market opens an
epoch. Further holds leave the epoch, policy and any isolated flag alone. -/
namespace Program.CrossDeficitHold
open LeanSVM Owner
open AccountView (dataPtr)

/-- The bound is explicit even before the session vector proof is available.
This loop examines at most sixteen sorted held markets. -/
def contains (p n target fuel : Ptr) : SolanaM Ptr := do
  if _h : fuel = 0 then return 0
  else
    if n == 0 then return 0
    let a ← inputAddr p 4
    if (← loadU32 a 0).toUInt64 == target then return 1
    contains (p+4) (n-1) target (fuel-1)
termination_by fuel.toNat
decreasing_by
  have nz : fuel.toNat ≠ 0 := fun z => _h (UInt64.toNat_inj.mp (by rw [z];rfl))
  change (fuel-1).toNat < fuel.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

def shift (p n target fuel : Ptr) : SolanaM Ptr := do
  if _h : fuel = 0 then return 0
  else
    if n == 0 then return 0
    let a ← inputAddr (p+4*(n-1)) 8
    let prev ← loadU32 a 0
    if prev.toUInt64 < target then return n
    storeU32 a 4 prev
    shift p (n-1) target (fuel-1)
termination_by fuel.toNat
decreasing_by
  have nz : fuel.toNat ≠ 0 := fun z => _h (UInt64.toNat_inj.mp (by rw [z];rfl))
  change (fuel-1).toNat < fuel.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

@[noinline] def insert (p : Ptr) (target : UInt32) : SolanaM Unit := do
  let n ← loadU32 p 0
  SolanaM.require (n < 16) 6042
  let i ← shift (p+4) n.toUInt64 target.toUInt64 16
  storeU32 (← inputAddr (p+4+4*i) 4) 0 target
  storeU32 p 0 (n+1)

@[noinline] def gate (s slot debt risk : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  let a := buf+16
  seed buf 0 a 95
  storeU64 a 0 0x5dffb8505b65ec69
  storeU8 a 8 7
  memcpy (a+9) (s+42) 40
  memcpy (a+49) slot 4
  storeU8 a 53 1
  memcpy (a+54) debt 16
  memcpy (a+70) (risk+213) 1
  memcpy (a+71) (risk+222) 8
  memcpy (a+79) (risk+214) 8
  memcpy (a+87) (risk+230) 8
  sysLogData buf 1

/-- Keep prepared trading and funding separate through both coefficient
checks. A positive open mark cannot pay an already realized obligation. -/
@[noinline] def prepare (dst slot risk size price : Ptr) (short : Bool) : SolanaM Unit := do
  Wide.product dst size price
  Wide.times dst dst 1000000
  if short then Wide.negate dst dst
  Wide.sub dst dst (slot+12)
  if ← Wide.sign dst then Wide.add dst dst (slot+44)
  else Wide.copy dst (slot+44)
  let funding := dst+16
  Wide.times funding (risk+181) size
  if !short then Wide.negate funding funding
  Wide.add funding funding (slot+28)
  Wide.add funding funding (slot+60)
  CancelKeeperRow.coefficient funding
  CancelKeeperRow.coefficient dst
  Wide.add dst dst funding

@[noinline] def hold (ctx session slot account : Ptr) : SolanaM Unit := do
  let s := dataPtr session
  let held := s+99
  let debt := ctx+112
  if !(← Wide.sign debt) then return ()
  let id ← loadU32 slot 0
  if (← contains (held+4) (← loadU32 held 0).toUInt64 id.toUInt64 16) != 0 then return ()
  requireWritable account 6028
  let risk := dataPtr account
  CrossDeficitPolicy.change risk
  let count ← loadU64 ctx 144
  SolanaM.require (count < 16) 6042
  storeU64 ctx 144 (count+1)
  -- Once the fixed destination runs out of room the final Borsh write will
  -- refuse. Continue emitting the attempted prefix. Each later market is fresh
  -- relative to all earlier additions because the portfolio is strictly sorted.
  if 103+4*(count+1) <= (← AccountView.dataLen session) then insert held id
  Wide.negate debt debt
  gate s slot debt risk

@[noinline] def visit (ctx ma session i : Ptr) : SolanaM Unit := do
  let slot ← inputAddr (PlacementInsert.ptr ma i) 96
  let account ← CrossDeficitPortfolio.riskAccount ctx slot
  let risk := dataPtr account
  let q ← loadU64 slot 4
  let size := PlacementPortfolio.size q
  let price ← loadU64 risk 135
  let short := q >= 0x8000000000000000
  prepare (ctx+112) slot risk size price short
  hold ctx session slot account
  if (← loadU8 risk 213) != 0 then
    PlacementTotals.claim (ctx+80) slot risk size price short
    if !(← Wide.sign (ctx+80)) then Wide.add (ctx+96) (ctx+96) (ctx+80)

@[noinline] def group (ctx ma session count i : Ptr) : SolanaM Unit := do
  if count <= i then return ()
  visit ctx ma session i
  if count <= i+1 then return ()
  visit ctx ma session (i+1)
  if count <= i+2 then return ()
  visit ctx ma session (i+2)
  if count <= i+3 then return ()
  visit ctx ma session (i+3)

end Program.CrossDeficitHold
