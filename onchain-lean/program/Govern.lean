import Owner

/-! Mutations of existing schema-7 governance records in the local profile. -/
namespace Program.Govern
open LeanSVM Program.Owner

@[inline] def record (acc pid size tag : Ptr) (versionCode : UInt64 := 6004) : SolanaM Unit := do
  requireNonDup acc
  requireKeyEq (AccountView.ownerPtr acc) pid
  check ((← AccountView.dataLen acc) == size)
  let a := AccountView.dataPtr acc
  check ((← loadU64 a 0) == tag)
  SolanaM.require ((← loadU8 a 8) == 7) versionCode

@[inline] def checkAddress (acc pid buf count out : Ptr) : SolanaM Unit := do
  check ((← createProgramAddress buf count pid out) == 0)
  requireKeyEq out (AccountView.keyPtr acc)

@[noinline] def authority (governor protocol domain pid : Ptr) : SolanaM Unit := do
  requireNonDup governor
  requireSigner governor
  record protocol pid 42 0x288348732b65272d
  let p := AccountView.dataPtr protocol
  let cfg ← stackAlloc 72
  storeU64 cfg 32 0x676663
  seed cfg 0 (cfg+32) 3
  seed cfg 16 (p+9) 1
  checkAddress protocol pid cfg 2 (cfg+40)
  requireKeyEq (p+10) (AccountView.keyPtr governor)
  record domain pid 82 0x1b7329923fe7bfa7
  let d := AccountView.dataPtr domain
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6e69616d6f64
  seed buf 0 (buf+48) 6
  seed buf 16 (d+10) 2
  seed buf 32 (d+9) 1
  checkAddress domain pid buf 3 (buf+56)

@[noinline] def marketState (domain market state pid stateCode : Ptr) : SolanaM Unit := do
  record market pid 83 0x9ac6e30037d5bedb
  requireWritable market
  let m := AccountView.dataPtr market
  requireKeyEq (m+10) (AccountView.keyPtr domain)
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 (m+42) 4
  seed buf 32 (m+9) 1
  checkAddress market pid buf 3 (buf+56)
  -- ReviseMaintenance groups the state version and active status under Fault::Market.
  record state pid 51 0xc2a4605fd77b7d00 stateCode
  requireWritable state
  let st := AccountView.dataPtr state
  requireKeyEq (st+10) (AccountView.keyPtr market)
  storeU64 buf 48 0x65746174736d
  seed buf 32 (st+9) 1
  checkAddress state pid buf 3 (buf+56)

@[noinline] def role (domain acc pid ix : Ptr) : SolanaM Unit := do
  record acc pid 88 0x9afdf9e918c5db2e
  requireWritable acc
  let a := AccountView.dataPtr acc
  requireKeyEq (a+10) (AccountView.keyPtr domain)
  let buf ← stackAlloc 136
  storeU64 buf 96 0x656c6f72
  seed buf 0 (buf+96) 4
  seed buf 16 (AccountView.dataPtr domain + 10) 2
  seed buf 32 (a+74) 4
  seed buf 48 (a+78) 1
  seed buf 64 (a+42) 32
  seed buf 80 (a+9) 1
  checkAddress acc pid buf 6 (buf+104)
  let expiry ← loadU64 ix 8
  if expiry == 0 then
    storeU64 a 79 0
    storeU8 a 87 0
    return ()
  let time ← stackAlloc 40
  check ((← getClock time) == 0)
  let now ← loadU64 time 32
  SolanaM.require ((expiry ^^^ 0x8000000000000000) > (now ^^^ 0x8000000000000000)) 6001
  storeU64 a 79 expiry
  storeU8 a 87 1

@[noinline] def risk (domain market acc pid : Ptr) : SolanaM Unit := do
  record acc pid 243 0x0daa795200b17e82
  requireWritable acc
  let a := AccountView.dataPtr acc
  let m := AccountView.dataPtr market
  requireKeyEq (a+11) (AccountView.keyPtr domain)
  requireKeyEq (a+43) (AccountView.keyPtr market)
  SolanaM.require ((← loadU32 a 75) == (← loadU32 m 42)) 6004
  check ((← loadU8 a 242) <= 1)
  let buf ← stackAlloc 112
  storeU64 buf 64 0x616e735f6b736972
  storeU8 buf 72 112
  seed buf 0 (buf+64) 9
  seed buf 16 (AccountView.dataPtr domain + 10) 2
  seed buf 32 (m+42) 4
  seed buf 48 (a+9) 1
  checkAddress acc pid buf 4 (buf+80)

@[inline] def legalStatus (old new : UInt8) :=
  (old ≤ 1 && new ≤ 1 && old != new) || (old == 2 && new == 3)

@[noinline] def setStatus (st ix : Ptr) : SolanaM Unit := do
  let old ← loadU8 st 50
  let new ← loadU8 ix 16
  SolanaM.require ((← loadU64 st 42) == (← loadU64 ix 8) && legalStatus old new) 6007
  storeU8 st 50 new
  bump st 42

@[noinline] def configure (m st ix : Ptr) : SolanaM Unit := do
  let im ← loadU16 ix 48
  let mm ← loadU16 ix 50
  let feed := (← loadU64 ix 16) ||| (← loadU64 ix 24) ||| (← loadU64 ix 32) ||| (← loadU64 ix 40)
  SolanaM.require ((← loadU64 st 42) == (← loadU64 ix 8) && (← loadU8 st 50) == 0 &&
    feed != 0 && im <= 10000 && mm < 10000 && mm <= im) 6007
  memcpy (m+47) (ix+16) 36
  bump st 42

@[noinline] def event (m st a rev : Ptr) (previous : UInt16) : SolanaM Unit := do
  let buf ← stackAlloc 104
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 81
  storeU64 e 0 0x0c421b9c39f113d8
  storeU8 e 8 7
  storeU64 e 9 (← getClockSlot)
  memcpy (e+17) (m+10) 36
  storeU64 e 53 rev
  storeU64 e 61 (← loadU64 st 42)
  storeU64 e 69 (← loadU64 a 230)
  storeU16 e 77 previous
  storeU16 e 79 (← loadU16 m 81)
  sysLogData buf 1

@[noinline] def revise (m st a ix : Ptr) : SolanaM Unit := do
  let rev ← loadU64 ix 8
  let previous ← loadU16 m 81
  let bps ← loadU16 ix 16
  let im ← loadU16 m 79
  SolanaM.require ((← loadU8 st 50) == 2 && (← loadU64 st 42) == rev &&
    (← loadU64 a 169) == rev && (← loadU16 a 177) == im && (← loadU16 a 179) == previous &&
    (← loadU64 a 230) != 0 && (← loadU8 a 213) == 0 && bps != previous &&
    bps < 10000 && bps <= im) 6007
  storeU16 m 81 bps
  storeU16 a 179 bps
  bump st 42
  storeU64 a 169 (rev+1)
  bump a 230
  event m st a rev previous

-- ReviseMaintenance checks live status with the state version, before
-- inspecting the risk record. Other users of marketState allow other statuses.
@[inline] def live (st : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 st 50) == 2) 6007

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  if n == 4 then
    let (g,p,d,r,ix,pid) ← Input.parse4 input
    check (ix.len == 16)
    check ((← loadU64 ix.ptr 0) == 0x974bd1a862a2df24)
    authority g p d pid
    role d r pid ix.ptr
    return ()
  if n == 5 then
    let (g,p,d,m,st,ix,pid) ← Input.parse5 input
    authority g p d pid
    marketState d m st pid 6004
    if ix.len == 17 then
      check ((← loadU64 ix.ptr 0) == 0xb69b8dc86b53af65)
      setStatus (AccountView.dataPtr st) ix.ptr
      return ()
    check (ix.len == 52)
    check ((← loadU64 ix.ptr 0) == 0xfc05c976c8bdfceb)
    configure (AccountView.dataPtr m) (AccountView.dataPtr st) ix.ptr
    return ()
  check (n == 6)
  let (g,p,d,m,st,a,ix,pid) ← Input.parse6 input
  check (ix.len == 18)
  check ((← loadU64 ix.ptr 0) == 0x9fc6950b7b1ffb52)
  authority g p d pid
  marketState d m st pid 6007
  live (AccountView.dataPtr st)
  risk d m a pid
  revise (AccountView.dataPtr m) (AccountView.dataPtr st) (AccountView.dataPtr a) ix.ptr

end Program.Govern
