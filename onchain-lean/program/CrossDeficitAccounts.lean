import MarketReserves
import OrderStart

/-! Accounts shared by the permissionless cross-session management instructions.
The active-session word follows the *serialized* last slot. -/
namespace Program.CrossDeficitAccounts
open LeanSVM Owner
open AccountView (dataPtr keyPtr dataLen nextCursor)
open MarketReserves (record)

@[noinline] def headers (d ma s pid : Ptr) : SolanaM Unit := do
  requireNonDup ma 2040
  requireNonDup s 2040
  record d pid 82 0x1b7329923fe7bfa7
  record ma pid 162 0x30a1c450c38e1198
  let n := (← loadU32 (dataPtr ma) 150).toUInt64
  check (162 + n*96 <= (← dataLen ma))
  record s pid 103 0x6fbce88b6dae3640
  let m := (← loadU32 (dataPtr s) 99).toUInt64
  check ((← loadU8 (dataPtr s) 98) <= 1 && 103 + m*4 <= (← dataLen s))
  requireWritable ma 2000
  requireWritable s 2000

@[noinline] def margin (d ma pid : Ptr) : SolanaM Unit := do
  OrderStart.marginKey ma pid
  let a := dataPtr ma
  requireKeyEq (a+10) (keyPtr d) 2001
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 78) == 1 && (← loadU8 a 79) == 0 &&
    (← loadU16 a 80) == 0 && (← loadU8 a 82) == 0) 6006

@[noinline] def sessionKey (ma s pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 0x737365735f71696c
  storeU32 buf 72 0x6e6f69
  seed buf 0 (buf+64) 11
  seed buf 16 (keyPtr ma) 32
  seed buf 32 (dataPtr s+74) 8
  seed buf 48 (dataPtr s+9) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+80)) == 0) Err.invalidSeeds
  requireKeyEq (buf+80) (keyPtr s) Err.invalidSeeds

@[noinline] def session (d ma s pid : Ptr) : SolanaM Unit := do
  sessionKey ma s pid
  let a := dataPtr s
  let p := dataPtr ma
  requireKeyEq (a+10) (keyPtr d) 2001
  requireKeyEq (a+42) (keyPtr ma) 2001
  let id ← loadU64 a 74
  let n := (← loadU32 p 150).toUInt64
  let active ← inputAddr (p+154+n*96) 8
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 98) == 0 && id != 0 &&
    (← loadU64 active 0) == id) 6042

def checkRows (cursor n seen : Ptr) : SolanaM Unit := do
  if h : n = 0 then return ()
  else
    let k ← rawLoadU8 cursor
    SolanaM.require (k != 1 && k != 2) 2040
    SolanaM.require ((k == 0 && seen == 0) || k == ABI.nonDupMarker) 6008
    checkRows (← nextCursor cursor) (n-1) (if k == 0 then 1 else seen)
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun z => h (UInt64.toNat_inj.mp (by rw [z];rfl))
  change (n-1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

def remaining (cursor n : Ptr) := checkRows cursor n 0

@[noinline] def checkStep (p a ix : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 a 90) == (← loadU64 ix 8) &&
    (← loadU64 p 101) == (← loadU64 ix 16)) 6042

@[noinline] def validate (d ma s pid first n ix : Ptr) : SolanaM Unit := do
  headers d ma s pid
  ProducerEnroll.domain d pid
  margin d ma pid
  session d ma s pid
  SolanaM.require (n <= 64) 6011
  remaining first n
  checkStep (dataPtr ma) (dataPtr s) ix

end Program.CrossDeficitAccounts
