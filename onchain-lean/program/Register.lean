import Create

/-! Directory, page and financial membership records in the local unified profile. -/
namespace Program.Register
open LeanSVM Owner

@[noinline] def layout (l pid : Ptr) : SolanaM Unit := do
  Govern.record l pid 64 0xd6f0d82b7c842afb 6021
  let a := AccountView.dataPtr l
  let buf ← stackAlloc 96
  storeU64 buf 48 0x79616c5f6b736972
  storeU32 buf 56 0x74756f
  seed buf 0 (buf+48) 11
  seed buf 16 (a+42) 4
  seed buf 32 (a+9) 1
  Govern.checkAddress l pid buf 3 (buf+64)

@[inline] def directorySeeds (buf mid side shard level path : Ptr) : SolanaM Unit := do
  storeU32 buf 164 0x72696472
  seed buf 0 (buf+164) 4
  seed buf 16 mid 4
  seed buf 32 side 1
  seed buf 48 shard 2
  seed buf 64 level 1
  seed buf 80 path 8

@[noinline] def directory (p pid : Ptr) : SolanaM Unit := do
  Govern.record p pid 34 0x8c8c9b403a5a808b 6021
  requireWritable p
  let a := AccountView.dataPtr p
  let buf ← stackAlloc 168
  directorySeeds buf (a+10) (a+14) (a+15) (a+17) (a+18)
  seed buf 96 (a+9) 1
  Govern.checkAddress p pid buf 7 (buf+128)

-- The six directory seeds need one more descriptor before the signer group.
@[inline] def allocate (g dst sys pid buf : Ptr) : SolanaM Unit := do
  check ((← tryFindProgramAddress buf 6 pid (buf+128) (buf+160)) == 0)
  requireKeyEq (buf+128) (AccountView.keyPtr dst)
  seed buf 96 (buf+160) 1
  seed buf 112 buf 7
  Create.invoke g dst sys pid 34 (buf+16)
  Create.init dst 0x8c8c9b403a5a808b (← loadU8 buf 160)

@[inline] def prepareRoot (g l dst sys pid ix : Ptr) (finish : SolanaM Unit) : SolanaM Unit := do
  Create.fresh g dst sys
  layout l pid
  let a := AccountView.dataPtr l
  let buf ← stackAlloc 184
  storeU8 buf 168 10
  storeU64 buf 176 0
  directorySeeds buf (a+42) (ix+8) (ix+9) (buf+168) (buf+176)
  allocate g dst sys pid buf
  finish

@[noinline] def root (g l dst sys pid ix : Ptr) : SolanaM Unit :=
  prepareRoot g l dst sys pid ix <| do
    let a := AccountView.dataPtr l
    SolanaM.require ((← loadU8 ix 8) <= 1 && (← loadU16 ix 9) < (← loadU16 a 54)) 6021
    let out := AccountView.dataPtr dst
    storeU32 out 10 (← loadU32 a 42)
    memcpy (out+14) (ix+8) 3
    storeU8 out 17 10

@[inline] def mark (a path : Ptr) : SolanaM Unit := do
  let old ← loadU64 a 26
  storeU64 a 26 (old ||| (1 <<< (path &&& 63)))

@[inline] def prepareChild (g p dst sys pid ix : Ptr) (finish : SolanaM Unit) : SolanaM Unit := do
  Create.fresh g dst sys
  directory p pid
  let a := AccountView.dataPtr p
  let buf ← stackAlloc 168
  directorySeeds buf (a+10) (a+14) (a+15) (ix+8) (ix+9)
  allocate g dst sys pid buf
  finish

@[noinline] def child (g p dst sys pid ix : Ptr) : SolanaM Unit :=
  prepareChild g p dst sys pid ix <| do
    let a := AccountView.dataPtr p
    let level ← loadU8 ix 8
    let path ← loadU64 ix 9
    let parent ← loadU8 a 17
    SolanaM.require (level < 10 && level+1 == parent && (path >>> 6) == (← loadU64 a 18) &&
      (parent != 10 || path < 16)) 6021
    mark a path
    let out := AccountView.dataPtr dst
    memcpy (out+10) (a+10) 7
    memcpy (out+17) (ix+8) 9

@[noinline] def emitPage (dst : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 80
  let e := buf+16
  seed buf 0 e 64
  storeU64 e 0 0x9c25a7d191e3cc45
  storeU8 e 8 7
  memcpy (e+9) (AccountView.dataPtr dst+10) 23
  memcpy (e+32) (AccountView.keyPtr dst) 32
  sysLogData buf 1

@[inline] def preparePage (g p dst sys pid ix : Ptr) (finish : UInt8 → SolanaM Unit) : SolanaM Unit := do
  Create.fresh g dst sys
  directory p pid
  let a := AccountView.dataPtr p
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x6b636974
  seed seeds 0 (seeds+145) 4
  seed seeds 16 (a+10) 4
  seed seeds 32 (a+14) 1
  seed seeds 48 (a+15) 2
  seed seeds 64 (ix+8) 8
  let bump ← Create.find dst pid seeds 5
  Create.invoke g dst sys pid 4393 seeds
  finish bump

@[noinline] def page (g p dst sys pid ix : Ptr) : SolanaM Unit :=
  preparePage g p dst sys pid ix fun bump => do
    let a := AccountView.dataPtr p
    let id ← loadU64 ix 8
    let path := id ^^^ 0x8000000000000000
    SolanaM.require ((← loadU8 a 17) == 0 && (path >>> 6) == (← loadU64 a 18)) 6021
    mark a path
    Create.init dst 0x8340c5cf9cc3b1ee bump
    let out := AccountView.dataPtr dst
    memcpy (out+10) (a+10) 7
    storeU64 out 17 id
    storeU64 out 25 1
    emitPage dst

@[noinline] def user (m pid : Ptr) (mode : UInt8) (fault : Ptr) : SolanaM Unit := do
  Govern.record m pid 1698 0x30a1c450c38e1198 fault
  let a := AccountView.dataPtr m
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6e696772616d
  seed buf 0 (buf+64) 6
  seed buf 16 (a+42) 32
  seed buf 32 (a+74) 4
  seed buf 48 (a+9) 1
  Govern.checkAddress m pid buf 4 (buf+72)
  SolanaM.require ((← loadU8 a 82) == 0 && (← loadU8 a 78) == mode) fault
  check ((← loadU32 a 150) <= 16)

@[inline] def prepareResidual (g d m dst sys pid : Ptr) (finish : UInt8 → SolanaM Unit) : SolanaM Unit := do
  Create.fresh g dst sys
  Create.domainRecord d pid
  let a := AccountView.dataPtr m
  check ((← AccountView.dataLen m) == 1698)
  let buf ← stackAlloc 168
  storeU64 buf 145 0x725f726564617274
  storeU64 buf 153 0x6c617564697365
  storeU16 buf 162 0
  seed buf 0 (buf+145) 15
  seed buf 16 (AccountView.keyPtr d) 32
  seed buf 32 (a+42) 32
  seed buf 48 (buf+162) 2
  let bump ← Create.find dst pid buf 4
  Create.invoke g dst sys pid 100 buf
  finish bump

@[noinline] def residual (g d m dst sys pid : Ptr) : SolanaM Unit :=
  prepareResidual g d m dst sys pid fun bump => do
    let a := AccountView.dataPtr m
    user m pid 0 6006
    requireKeyEq (a+10) (AccountView.keyPtr d)
    SolanaM.require ((← loadU16 a 80) == 0 && (← loadU8 a 79) <= 2) 6006
    Create.init dst 0x0e0fb2e4ecaecd73 bump
    let out := AccountView.dataPtr dst
    memcpy (out+10) (AccountView.keyPtr d) 32
    memcpy (out+42) (a+42) 32

@[noinline] def execution (g financial dst sys pid : Ptr) : SolanaM Unit := do
  Create.fresh g dst sys
  let buf ← stackAlloc 152
  storeU32 buf 145 0x63657865
  seed buf 0 (buf+145) 4
  seed buf 16 (AccountView.keyPtr financial) 32
  let bump ← Create.find dst pid buf 2
  Create.invoke g dst sys pid 124 buf
  Create.init dst 0xa82d6fe0ceb6c985 bump
  let out := AccountView.dataPtr dst
  memcpy (out+10) (AccountView.keyPtr financial) 32
  storeU64 out 108 1

@[noinline] def flatBlock (a n i : Ptr) : SolanaM Unit := do
  if n <= i then return ()
  SolanaM.require ((← loadU64 a 0) == 0) 6023
  if n <= i+1 then return ()
  SolanaM.require ((← loadU64 a 96) == 0) 6023
  if n <= i+2 then return ()
  SolanaM.require ((← loadU64 a 192) == 0) 6023
  if n <= i+3 then return ()
  SolanaM.require ((← loadU64 a 288) == 0) 6023

@[inline] def flat (a : Ptr) : SolanaM Unit := do
  let n := (← loadU32 a 150).toUInt64
  flatBlock (a+158) n 0
  flatBlock (a+542) n 4
  flatBlock (a+926) n 8
  flatBlock (a+1310) n 12

@[noinline] def cross (g m dst sys pid : Ptr) : SolanaM Unit := do
  execution g m dst sys pid
  user m pid 1 6005
  let a := AccountView.dataPtr m
  SolanaM.require ((← loadU8 a 79) == 0) 6005
  flat a
  let out := AccountView.dataPtr dst
  memcpy (out+42) (a+10) 32
  storeU8 out 74 1

@[noinline] def shard (l p : Ptr) : SolanaM UInt16 := do
  let shards ← loadU16 l 54
  SolanaM.require (0 < shards && shards <= 32 && (shards &&& (shards-1)) == 0) 6021
  let buf ← stackAlloc 80
  seed buf 0 (AccountView.keyPtr p) 32
  seed buf 16 (l+42) 4
  seed buf 32 (l+8) 1
  check ((← sha256 buf 3 (buf+48)) == 0)
  return (← loadU16 buf 48) &&& (shards-1)

@[noinline] def position (g l m p dst sys pid : Ptr) : SolanaM Unit := do
  execution g p dst sys pid
  layout l pid
  user m pid 0 6005
  let a := AccountView.dataPtr l
  requireKeyEq (a+10) (AccountView.dataPtr m+10)
  Govern.record p pid 157 0x3e53b672c047a967 6023
  let ip := AccountView.dataPtr p
  let buf ← stackAlloc 120
  storeU64 buf 80 0x6f7369
  seed buf 0 (buf+80) 3
  seed buf 16 (AccountView.keyPtr m) 32
  seed buf 32 (a+42) 4
  seed buf 48 (ip+42) 2
  seed buf 64 (ip+9) 1
  Govern.checkAddress p pid buf 5 (buf+88)
  requireKeyEq (ip+10) (AccountView.keyPtr m)
  SolanaM.require ((← loadU8 ip 44) == 0 && (← loadU32 ip 53) == (← loadU32 a 42) &&
    (← loadU64 ip 57) == 0) 6023
  let out := AccountView.dataPtr dst
  memcpy (out+42) (a+10) 32
  storeU32 out 75 (← loadU32 a 42)
  storeU16 out 79 (← shard a p)

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  if n == 6 then
    let (g,l,m,p,a,sys,ix,pid) ← Input.parse6 input
    check (ix.len == 8)
    check ((← loadU64 ix.ptr 0) == 0xbd9db49dfce6034f)
    position g l m p a sys pid
    return ()
  if n == 5 then
    let (g,d,m,a,sys,ix,pid) ← Input.parse5 input
    check (ix.len == 8)
    check ((← loadU64 ix.ptr 0) == 0x0328e865046217c2)
    residual g d m a sys pid
    return ()
  check (n == 4)
  let (g,p,a,sys,ix,pid) ← Input.parse4 input
  if ix.len == 8 then
    check ((← loadU64 ix.ptr 0) == 0x02acd4e5e0e401e7)
    cross g p a sys pid
    return ()
  if ix.len == 11 then
    check ((← loadU64 ix.ptr 0) == 0x4177c7304478b8f5)
    root g p a sys pid ix.ptr
    return ()
  if ix.len == 17 then
    check ((← loadU64 ix.ptr 0) == 0xff84350e102db036)
    child g p a sys pid ix.ptr
    return ()
  check (ix.len == 16)
  check ((← loadU64 ix.ptr 0) == 0xc67afa5aa14a6114)
  page g p a sys pid ix.ptr

end Program.Register
