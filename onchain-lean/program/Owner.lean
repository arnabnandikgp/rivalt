import LeanSVM.CPI
import LeanSVM.LogData
import Venue.Transfer

/-! Standalone schema-7 owner instruction subset for signed local equivalence.
Uses the same account seeds, signed discriminators and movement event as clearing. -/
namespace Program.Owner
open LeanSVM

@[inline] def check (b : Bool) := SolanaM.require b Err.invalidAccountData

@[inline] def bump (a : Ptr) (off : UInt64) : SolanaM Unit := do
  let old ← loadU64 a off
  SolanaM.require (old != 0xffffffffffffffff) 6010
  storeU64 a off (old + 1)

@[inline] def seed (buf off p len : Ptr) : SolanaM Unit := do
  storeU64 buf off p
  storeU64 buf (off + 8) len

@[noinline] def requireMargin (owner acc : AccountView) (pid fault : Ptr) : SolanaM Unit := do
  requireNonDup acc 2040
  requireWritable acc 2000
  requireKeyEq (AccountView.ownerPtr acc) pid Err.illegalOwner
  check ((← AccountView.dataLen acc) == 1698)
  let m := AccountView.dataPtr acc
  check ((← loadU64 m 0) == 0x30a1c450c38e1198)
  let k := AccountView.keyPtr owner
  requireKeyEq (m + 42) k Err.invalidSeeds
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6e696772616d
  seed buf 0 (buf + 64) 6
  seed buf 16 k 32
  seed buf 32 (m + 74) 4
  seed buf 48 (m + 9) 1
  check ((← createProgramAddress buf 4 pid (buf + 72)) == 0)
  requireKeyEq (buf + 72) (AccountView.keyPtr acc)
  SolanaM.require ((← loadU8 m 8) == 7 && (← loadU8 m 82) == 0) fault
  check ((← loadU32 m 150) <= 16)

@[noinline] def requirePosition (ma ip : AccountView) (pid : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr ma
  SolanaM.require ((← loadU8 m 78) == 0 && (← loadU8 m 79) == 0) 6006
  requireNonDup ip 2040
  requireWritable ip 2000
  requireKeyEq (AccountView.ownerPtr ip) pid Err.illegalOwner
  check ((← AccountView.dataLen ip) == 157)
  let p := AccountView.dataPtr ip
  check ((← loadU64 p 0) == 0x3e53b672c047a967)
  requireKeyEq (p + 10) (AccountView.keyPtr ma) Err.invalidSeeds
  let buf ← stackAlloc 120
  storeU64 buf 80 0x6f7369
  seed buf 0 (buf + 80) 3
  seed buf 16 (AccountView.keyPtr ma) 32
  seed buf 32 (p + 53) 4
  seed buf 48 (p + 42) 2
  seed buf 64 (p + 9) 1
  check ((← createProgramAddress buf 5 pid (buf + 88)) == 0)
  requireKeyEq (buf + 88) (AccountView.keyPtr ip)
  SolanaM.require ((← loadU8 p 8) == 7 && (← loadU8 p 44) == 0) 6005

/- The isolated movement tuple is a u64 and one Borsh bool. Deserialize
after validating the account context and before handler checks. -/
@[inline] def movementArgs (ix len tag : Ptr) : SolanaM Unit := do
  if tag == 0xbbe8ba5283778020 then
    SolanaM.require (len >= 17) Err.invalidInstructionData
    SolanaM.require ((← loadU8 ix 16) <= 1) Err.invalidInstructionData

@[noinline] def clearLeg (p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 p 4) == 0 && (← loadU64 p 12) == 0 &&
    (← loadU64 p 20) == 0 && (← loadU64 p 28) == 0 && (← loadU64 p 36) == 0 &&
    (← loadU64 p 44) == 0 && (← loadU64 p 52) == 0 && (← loadU64 p 60) == 0 &&
    (← loadU64 p 68) == 0 && (← loadU64 p 84) == 0 && (← loadU32 p 92) == 0) 6012

@[noinline] def block (start n i : UInt64) : SolanaM Unit := do
  if n <= i then return ()
  clearLeg start
  if n <= i + 1 then return ()
  clearLeg (start + 96)
  if n <= i + 2 then return ()
  clearLeg (start + 192)
  if n <= i + 3 then return ()
  clearLeg (start + 288)

@[noinline] def clear (m : Ptr) : SolanaM Unit := do
  let n := (← loadU32 m 150).toUInt64
  check (n <= 16)
  SolanaM.require ((← loadU64 m 91) == 0 && (← loadU64 m (154 + 96*n)) == 0) 6012
  block (m + 154) n 0
  block (m + 538) n 4
  block (m + 922) n 8
  block (m + 1306) n 12

@[noinline] def move (src dst : Ptr) (n : UInt64) : SolanaM Unit := do
  let a ← loadU64 src 0
  let b ← loadU64 dst 0
  SolanaM.require (Venue.Transfer.allowed 1000000000000000 a b n) 6009
  storeU64 src 0 (a - n)
  storeU64 dst 0 (b + n)

@[noinline] def emit (ma src dst : AccountView) (n kind : UInt64) : SolanaM Unit := do
  let buf ← stackAlloc 200
  let e := buf + 16
  let m := AccountView.dataPtr ma
  storeU64 buf 0 e
  storeU64 buf 8 178
  storeU64 e 0 0x7416e16beb64a174
  storeU8 e 8 7
  memcpy (e + 9) (m + 10) 32
  storeU64 e 41 (← getClockSlot)
  storeU64 e 49 (← loadU64 m 101)
  storeU8 e 57 kind.toUInt8
  memcpy (e + 58) (m + 42) 32
  memcpy (e + 90) (AccountView.keyPtr src) 32
  memcpy (e + 122) (AccountView.keyPtr dst) 32
  storeU64 e 154 n
  let a := if ma == src || kind == 3 then 83 else 45
  let b := if ma == dst || kind == 3 then 83 else 45
  storeU64 e 162 (← loadU64 (AccountView.dataPtr src) a)
  storeU64 e 170 (← loadU64 (AccountView.dataPtr dst) b)
  sysLogData buf 1

@[noinline] def delegate (m ix : Ptr) : SolanaM Unit := do
  let flags ← loadU8 ix 48
  let expiry ← loadU64 ix 40
  let empty := (← loadU64 ix 8) == 0 && (← loadU64 ix 16) == 0 &&
    (← loadU64 ix 24) == 0 && (← loadU64 ix 32) == 0
  if flags == 0 then
    SolanaM.require (empty && expiry == 0) 6001
  else
    let buf ← stackAlloc 40
    check ((← getClock buf) == 0)
    let now ← loadU64 buf 32
    let limit : UInt8 := if (← loadU8 m 79) == 1 then 15 else 7
    SolanaM.require (!empty && flags <= limit &&
      (expiry ^^^ 0x8000000000000000) > (now ^^^ 0x8000000000000000)) 6001
  bump m 101
  memcpy (m + 109) (ix + 8) 41

/-- Scan populated slots in descending order. Each copy has disjoint endpoints.
Borsh puts the session just beyond the last slot. It must be zero before moving. -/
@[noinline] def shift (base n target cursor i : UInt64) : SolanaM UInt64 := do
  if n <= i then return cursor
  let x := base + 96 * i
  let old := (← loadU32 x 0).toUInt64
  SolanaM.require (old != target) 6007
  if old < target then return cursor
  memcpy (x + 96) x 96
  return i

/-- The first two records are an ordinary signer wallet and a writable
margin. A read-only market may refer back to the signer, but it has the
wrong owner. Reusing the writable margin is a duplicate-account error. -/
@[inline] def marketRecord (market pid : Ptr) : SolanaM Unit := do
  let marker ← rawLoadU8 market
  requireNonDup market (if marker == 0 then Err.illegalOwner else 2040)
  requireKeyEq (AccountView.ownerPtr market) pid Err.illegalOwner

@[noinline] def marketContext (m market pid : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 m 78) == 1) 6006
  marketRecord market pid
  check ((← AccountView.dataLen market) == 83)
  let a := AccountView.dataPtr market
  check ((← loadU64 a 0) == 0x9ac6e30037d5bedb)
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf + 48) 6
  seed buf 16 (a + 42) 4
  seed buf 32 (a + 9) 1
  check ((← createProgramAddress buf 3 pid (buf + 56)) == 0)
  requireKeyEq (buf + 56) (AccountView.keyPtr market)
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 46) == 1) 6006
  requireKeyEq (a + 10) (m + 10) 6006

@[noinline] def attach (m market pid : Ptr) : SolanaM Unit := do
  marketContext m market pid
  let a := AccountView.dataPtr market
  let n := (← loadU32 m 150).toUInt64
  check (n <= 16)
  let base := m + 154
  SolanaM.require ((← loadU64 base (96*n)) == 0) 6042
  SolanaM.require (n < 16) 6011
  let target := (← loadU32 a 42).toUInt64
  let pos ← shift base n target n 14
  let pos ← shift base n target pos 13
  let pos ← shift base n target pos 12
  let pos ← shift base n target pos 11
  let pos ← shift base n target pos 10
  let pos ← shift base n target pos 9
  let pos ← shift base n target pos 8
  let pos ← shift base n target pos 7
  let pos ← shift base n target pos 6
  let pos ← shift base n target pos 5
  let pos ← shift base n target pos 4
  let pos ← shift base n target pos 3
  let pos ← shift base n target pos 2
  let pos ← shift base n target pos 1
  let pos ← shift base n target pos 0
  let x := base + 96 * pos
  storeU32 x 0 target.toUInt32
  storeU64 x 4 0
  storeU64 x 12 0
  storeU64 x 20 0
  storeU64 x 28 0
  storeU64 x 36 0
  storeU64 x 44 0
  storeU64 x 52 0
  storeU64 x 60 0
  storeU64 x 68 0
  storeU64 x 76 1
  storeU64 x 84 0
  storeU32 x 92 0
  storeU64 base (96*(n+1)) 0
  storeU32 m 150 (n+1).toUInt32
  bump m 101

/- Both margin constraints precede decoding the transfer amount. -/
@[inline] def transferCheck (owner ma other : AccountView) (pid len : Ptr) : SolanaM Unit := do
  requireMargin owner ma pid 6005
  requireMargin owner other pid 6008
  requireKeyNe (AccountView.keyPtr ma) (AccountView.keyPtr other) 6008
  requireKeyEq (AccountView.dataPtr ma + 10) (AccountView.dataPtr other + 10) 6008
  SolanaM.require (len >= 16) Err.invalidInstructionData

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  if n == 2 then
    let (owner, ma, ix, pid) ← Input.parse2 input
    requireNonDup owner
    requireSigner owner
    requireMargin owner ma pid 6005
    let m := AccountView.dataPtr ma
    if ix.len == 49 then
      check ((← loadU64 ix.ptr 0) == 0xb580eb6c4c2e1ef2)
      delegate m ix.ptr
      return ()
    check (ix.len == 8)
    check ((← loadU64 ix.ptr 0) == 0x65c98451b3bd65eb)
    clear m
    SolanaM.require ((← loadU8 m 79) == 0 && (← loadU64 m 83) == 0 &&
      (← loadU16 m 99) == 0) 6012
    bump m 101
    storeU8 m 82 1
    return ()
  check (n == 3)
  let (owner, ma, other, ix, pid) ← Input.parse3 input
  requireNonDup owner
  requireSigner owner
  let m := AccountView.dataPtr ma
  let p := AccountView.dataPtr other
  check (ix.len >= 8)
  let tag ← loadU64 ix.ptr 0
  if tag == 0x286f73997f1625a5 then
    transferCheck owner ma other pid ix.len
    clear m
    let amount ← loadU64 ix.ptr 8
    move (m + 83) (p + 83) amount
    bump m 101
    bump p 101
    emit ma ma other amount 3
    return ()
  requireMargin owner ma pid 6006
  if tag == 0x5a17523f48bfdf74 then
    attach m other pid
    return ()
  requirePosition ma other pid
  movementArgs ix.ptr ix.len tag
  clearLeg (p + 53)
  if tag == 0xaa4ea730f1878f3b then
    SolanaM.require ((← loadU64 p 45) == 0) 6012
    let children ← loadU16 m 99
    SolanaM.require (children > 0) 6010
    storeU16 m 99 (children - 1)
    storeU8 p 44 1
    bump p 129
    bump m 101
    return ()
  check (ix.len >= 17 && tag == 0xbbe8ba5283778020)
  clear m
  let amount ← loadU64 ix.ptr 8
  let into ← loadU8 ix.ptr 16
  check (into <= 1)
  if into == 1 then
    move (m + 83) (p + 45) amount
    bump m 101
    emit ma ma other amount 2
  else
    move (p + 45) (m + 83) amount
    bump m 101
    emit ma other ma amount 2

end Program.Owner
