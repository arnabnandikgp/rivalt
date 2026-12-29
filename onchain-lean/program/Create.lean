import Govern

/-! Schema-7 local creation, starting with fresh, empty system accounts.
Build the same single CreateAccount instruction as the Rust initializer.
Rent uses the exact integral threshold from the local profile. -/
namespace Program.Create
open LeanSVM Owner

@[noinline] def fresh (payer dst sys : AccountView) : SolanaM Unit := do
  requireNonDup payer
  requireSigner payer
  requireWritable payer
  requireNonDup dst
  requireWritable dst
  requireNonDup sys
  CPI.checkSystemProg sys
  check (← AccountView.isExecutable sys)
  requireKeyEq (AccountView.ownerPtr dst) (AccountView.keyPtr sys)
  check ((← AccountView.lamports dst) == 0)
  check ((← AccountView.dataLen dst) == 0)
  check (!(← AccountView.isExecutable dst))

@[noinline] def rent (space : UInt64) : SolanaM UInt64 := do
  let r ← stackAlloc 24
  check ((← getRent r) == 0)
  let rate ← loadU64 r 0
  let threshold ← loadU64 r 8
  check (threshold == 0x3ff0000000000000 && rate > 0)
  check (space <= 10240 && rate <= 0x1fffffffffffff / 10368)
  return (space + 128) * rate

-- Up to five address seeds, then the bump. The group descriptor is
-- at 96, the address at 112, the bump at 144 and the seed tag at 145.
@[inline] def find (dst pid seeds count : Ptr) : SolanaM UInt8 := do
  check (count <= 5)
  check ((← tryFindProgramAddress seeds count pid (seeds+112) (seeds+144)) == 0)
  requireKeyEq (seeds+112) (AccountView.keyPtr dst)
  seed seeds (count*16) (seeds+144) 1
  seed seeds 96 seeds (count+1)
  loadU8 seeds 144

@[noinline] def invoke (payer dst sys pid space seeds : Ptr) : SolanaM Unit := do
  let amount ← rent space
  let buf ← stackAlloc 240
  let metas := buf+40
  let infos := buf+72
  let payload := buf+184
  storeU32 payload 0 0
  storeU64 payload 4 amount
  storeU64 payload 12 space
  memcpy (payload+20) pid 32
  CPI.writeMeta metas payer 1 1
  CPI.writeMeta (metas+16) dst 1 1
  CPI.writeAccountInfo infos payer
  CPI.writeAccountInfo (infos+56) dst
  CPI.writeInstruction buf (AccountView.keyPtr sys) metas 2 payload 52
  let rc ← sysInvokeSignedC buf infos 2 (seeds+96) 1
  SolanaM.require (rc == 0) rc
  check ((← AccountView.dataLen dst) == space)
  requireKeyEq (AccountView.ownerPtr dst) pid

@[inline] def init (acc tag : Ptr) (bump : UInt8) : SolanaM Unit := do
  let a := AccountView.dataPtr acc
  storeU64 a 0 tag
  storeU8 a 8 7
  storeU8 a 9 bump

@[inline] def localKey (k : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 k 0) == 0x97fb142e86b23b99 &&
    (← loadU64 k 8) == 0x2413cf0fe8566fa9 && (← loadU64 k 16) == 0x9df63028cdc6fb69 &&
    (← loadU64 k 24) == 0xcdcdec83e460f63b) 6001

@[inline] def prepareProtocol (payer dst sys pid : Ptr)
    (finish : UInt8 → SolanaM Unit) : SolanaM Unit := do
  fresh payer dst sys
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x676663
  seed seeds 0 (seeds+145) 3
  let bump ← find dst pid seeds 1
  invoke payer dst sys pid 42 seeds
  finish bump

@[noinline] def protocol (payer dst sys pid : Ptr) : SolanaM Unit :=
  prepareProtocol payer dst sys pid fun bump => do
    let k := AccountView.keyPtr payer
    localKey k
    init dst 0x288348732b65272d bump
    memcpy (AccountView.dataPtr dst+10) k 32

@[inline] def nonzero (k : Ptr) : SolanaM Bool := do
  return ((← loadU64 k 0) ||| (← loadU64 k 8) ||| (← loadU64 k 16) ||| (← loadU64 k 24)) != 0

@[inline] def prepareSigning (payer domain dst sys pid : Ptr)
    (finish : UInt8 → SolanaM Unit) : SolanaM Unit := do
  fresh payer dst sys
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x6e676973
  seed seeds 0 (seeds+145) 4
  let d := AccountView.keyPtr domain
  seed seeds 16 d 32
  let bump ← find dst pid seeds 2
  invoke payer dst sys pid 76 seeds
  finish bump

@[noinline] def signing (payer domain dst sys pid ix : Ptr) : SolanaM Unit :=
  prepareSigning payer domain dst sys pid fun bump => do
    let d := AccountView.keyPtr domain
    SolanaM.require (← nonzero (ix+8)) 6002
    init dst 0x639d0f8ee9227462 bump
    let a := AccountView.dataPtr dst
    memcpy (a+10) d 32
    memcpy (a+42) (ix+8) 32
    storeU16 a 74 7

@[noinline] def domainRecord (d pid : Ptr) : SolanaM Unit := do
  Govern.record d pid 82 0x1b7329923fe7bfa7
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6e69616d6f64
  seed buf 0 (buf+48) 6
  seed buf 16 (AccountView.dataPtr d+10) 2
  seed buf 32 (AccountView.dataPtr d+9) 1
  Govern.checkAddress d pid buf 3 (buf+56)

@[noinline] def marketRecord (m pid : Ptr) : SolanaM Unit := do
  Govern.record m pid 83 0x9ac6e30037d5bedb
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 (AccountView.dataPtr m+42) 4
  seed buf 32 (AccountView.dataPtr m+9) 1
  Govern.checkAddress m pid buf 3 (buf+56)

@[inline] def prepareMargin (payer dst sys pid ix : Ptr)
    (finish : UInt8 → SolanaM Unit) : SolanaM Unit := do
  fresh payer dst sys
  let seeds ← stackAlloc 160
  let k := AccountView.keyPtr payer
  storeU64 seeds 145 0x6e696772616d
  seed seeds 0 (seeds+145) 6
  seed seeds 16 k 32
  seed seeds 32 (ix+8) 4
  let bump ← find dst pid seeds 3
  invoke payer dst sys pid 1698 seeds
  finish bump

@[noinline] def margin (payer d dst sys pid ix : Ptr) : SolanaM Unit :=
  prepareMargin payer dst sys pid ix fun bump => do
    let k := AccountView.keyPtr payer
    domainRecord d pid
    SolanaM.require ((← loadU8 ix 12) <= 1) 6006
    init dst 0x30a1c450c38e1198 bump
    let a := AccountView.dataPtr dst
    memcpy (a+10) (AccountView.keyPtr d) 32
    memcpy (a+42) k 32
    memcpy (a+74) (ix+8) 5
    storeU64 a 101 1

@[inline] def prepareIsolated (payer ma m dst sys pid ix : Ptr)
    (finish : UInt8 → SolanaM Unit) : SolanaM Unit := do
  fresh payer dst sys
  let seeds ← stackAlloc 160
  let k := AccountView.keyPtr ma
  let mid := AccountView.dataPtr m+42
  storeU32 seeds 145 0x6f7369
  seed seeds 0 (seeds+145) 3
  seed seeds 16 k 32
  seed seeds 32 mid 4
  seed seeds 48 (ix+8) 2
  let bump ← find dst pid seeds 4
  invoke payer dst sys pid 157 seeds
  finish bump

@[noinline] def isolated (payer ma m dst sys pid ix : Ptr) : SolanaM Unit :=
  prepareIsolated payer ma m dst sys pid ix fun bump => do
    let k := AccountView.keyPtr ma
    let mid := AccountView.dataPtr m+42
    requireMargin payer ma pid 6006
    marketRecord m pid
    let par := AccountView.dataPtr ma
    requireKeyEq (par+10) (AccountView.dataPtr m+10) 6004
    SolanaM.require ((← loadU8 par 78) == 0 && (← loadU8 par 79) == 0) 6006
    let children ← loadU16 par 99
    SolanaM.require (children != 65535) 6011
    storeU16 par 99 (children+1)
    Owner.bump par 101
    init dst 0x3e53b672c047a967 bump
    let a := AccountView.dataPtr dst
    memcpy (a+10) k 32
    storeU16 a 42 (← loadU16 ix 8)
    storeU32 a 53 (← loadU32 mid 0)
    storeU64 a 129 1

@[inline] def prepareGrant (payer d m dst sys pid ix : Ptr)
    (finish : UInt8 → SolanaM Unit) : SolanaM Unit := do
  fresh payer dst sys
  marketRecord m pid
  requireKeyEq (AccountView.dataPtr m+10) (AccountView.keyPtr d)
  let mid := AccountView.dataPtr m+42
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x656c6f72
  seed seeds 0 (seeds+145) 4
  seed seeds 16 (AccountView.dataPtr d+10) 2
  seed seeds 32 mid 4
  seed seeds 48 (ix+8) 1
  seed seeds 64 (ix+9) 32
  let bump ← find dst pid seeds 5
  invoke payer dst sys pid 88 seeds
  finish bump

@[noinline] def grant (payer d m dst sys pid ix : Ptr) : SolanaM Unit :=
  prepareGrant payer d m dst sys pid ix fun bump => do
    let mid := AccountView.dataPtr m+42
    let tag ← loadU8 ix 8
    let expiry ← loadU64 ix 41
    let clock ← stackAlloc 40
    check ((← getClock clock) == 0)
    let now ← loadU64 clock 32
    SolanaM.require (tag >= 1 && tag <= 3 && (← nonzero (ix+9)) &&
      (expiry ^^^ 0x8000000000000000) > (now ^^^ 0x8000000000000000)) 6001
    init dst 0x9afdf9e918c5db2e bump
    let a := AccountView.dataPtr dst
    memcpy (a+10) (AccountView.keyPtr d) 32
    memcpy (a+42) (ix+9) 32
    storeU32 a 74 (← loadU32 mid 0)
    storeU8 a 78 tag
    storeU64 a 79 expiry
    storeU8 a 87 1

@[noinline] def protocolRecord (payer p pid : Ptr) : SolanaM Unit := do
  Govern.record p pid 42 0x288348732b65272d
  let a := AccountView.dataPtr p
  let cfg ← stackAlloc 72
  storeU64 cfg 32 0x676663
  seed cfg 0 (cfg+32) 3
  seed cfg 16 (a+9) 1
  Govern.checkAddress p pid cfg 2 (cfg+40)
  requireKeyEq (a+10) (AccountView.keyPtr payer)

@[inline] def prepareLayout (payer protocol m dst sys pid : Ptr)
    (finish : UInt8 → SolanaM Unit) : SolanaM Unit := do
  fresh payer dst sys
  protocolRecord payer protocol pid
  marketRecord m pid
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x79616c5f6b736972
  storeU32 seeds 153 0x74756f
  seed seeds 0 (seeds+145) 11
  seed seeds 16 (AccountView.dataPtr m+42) 4
  let bump ← find dst pid seeds 2
  invoke payer dst sys pid 64 seeds
  finish bump

@[noinline] def layout (payer protocol m dst sys pid ix : Ptr) : SolanaM Unit :=
  prepareLayout payer protocol m dst sys pid fun bump => do
    let tick ← loadU64 ix 8
    let shards ← loadU16 ix 16
    let cap ← loadU64 ix 18
    SolanaM.require (tick > 0 && tick <= 1000000000000000 && shards > 0 &&
      shards <= 32 && (shards &&& (shards-1)) == 0 && cap > 0) 6021
    init dst 0xd6f0d82b7c842afb bump
    let a := AccountView.dataPtr dst
    memcpy (a+10) (AccountView.dataPtr m+10) 36
    memcpy (a+46) (ix+8) 18

@[inline] def prepareListing (payer d m st sys pid ix : Ptr)
    (finish : UInt8 → UInt8 → SolanaM Unit) : SolanaM Unit := do
  requireWritable d
  fresh payer m sys
  fresh payer st sys
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x74656b72616d
  seed seeds 0 (seeds+145) 6
  seed seeds 16 (ix+8) 4
  let mb ← find m pid seeds 2
  invoke payer m sys pid 83 seeds
  storeU64 seeds 145 0x65746174736d
  let sb ← find st pid seeds 2
  invoke payer st sys pid 51 seeds
  finish mb sb

@[noinline] def listing (payer d m st sys pid ix : Ptr) : SolanaM Unit :=
  prepareListing payer d m st sys pid ix fun mb sb => do
    let id ← loadU32 ix 8
    let dom := AccountView.dataPtr d
    SolanaM.require (id == (← loadU32 dom 78) && (← loadU8 ix 12) <= 1) 6007
    SolanaM.require (id != 0xffffffff) 6010
    storeU32 dom 78 (id+1)
    init m 0x9ac6e30037d5bedb mb
    memcpy (AccountView.dataPtr m+10) (AccountView.keyPtr d) 32
    memcpy (AccountView.dataPtr m+42) (ix+8) 5
    init st 0xc2a4605fd77b7d00 sb
    memcpy (AccountView.dataPtr st+10) (AccountView.keyPtr m) 32
    storeU64 (AccountView.dataPtr st) 42 1

@[noinline] def domainAccount (g d sys pid ix : Ptr) : SolanaM UInt8 := do
  fresh g d sys
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x6e69616d6f64
  seed seeds 0 (seeds+145) 6
  seed seeds 16 (ix+8) 2
  let bump ← find d pid seeds 2
  invoke g d sys pid 82 seeds
  return bump

@[noinline] def vaultAuthority (auth pid ix : Ptr) : SolanaM UInt8 := do
  requireNonDup auth
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x75615f746c756176
  storeU16 seeds 153 0x6874
  storeU16 seeds 158 0
  seed seeds 0 (seeds+145) 10
  seed seeds 16 (ix+8) 2
  seed seeds 32 (seeds+158) 2
  find auth pid seeds 3

@[inline] def vaultAccount (g mint auth vault token sys pid ix : Ptr) : SolanaM UInt8 := do
  fresh g vault sys
  requireNonDup mint
  requireNonDup token
  CPI.checkTokenProg token
  check (← AccountView.isExecutable token)
  let owner := AccountView.keyPtr token
  requireKeyEq (AccountView.ownerPtr mint) owner
  check ((← AccountView.dataLen mint) == 82)
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x746c756176
  storeU16 seeds 158 0
  seed seeds 0 (seeds+145) 5
  seed seeds 16 (ix+8) 2
  seed seeds 32 (seeds+158) 2
  seed seeds 48 (AccountView.keyPtr mint) 32
  let bump ← find vault pid seeds 4
  invoke g vault sys owner 165 seeds
  CPI.tokenInitializeAccount3 token vault mint (AccountView.keyPtr auth)
  return bump

@[noinline] def cashAccount (g ledger sys pid ix : Ptr) : SolanaM UInt8 := do
  fresh g ledger sys
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x68736163
  storeU16 seeds 158 0
  seed seeds 0 (seeds+145) 4
  seed seeds 16 (ix+8) 2
  seed seeds 32 (seeds+158) 2
  let bump ← find ledger pid seeds 3
  invoke g ledger sys pid 76 seeds
  return bump

@[inline] def prepareDomain (g p mint d auth vault ledger token sys pid ix : Ptr)
    (finish : UInt8 → UInt8 → UInt8 → UInt8 → SolanaM Unit) : SolanaM Unit := do
  protocolRecord g p pid
  let db ← domainAccount g d sys pid ix
  let ab ← vaultAuthority auth pid ix
  let vb ← vaultAccount g mint auth vault token sys pid ix
  let lb ← cashAccount g ledger sys pid ix
  finish db ab vb lb

@[inline] def collateral (g p mint d auth vault ledger token sys pid ix : Ptr) : SolanaM Unit :=
  prepareDomain g p mint d auth vault ledger token sys pid ix fun db ab vb lb => do
    let m := AccountView.dataPtr mint
    SolanaM.require ((← loadU8 m 44) == 6 && (← loadU8 m 45) == 1 && (← loadU32 m 46) == 0) 6003
    SolanaM.require ((← loadU16 ix 8) == 0) 6002
    init d 0x1b7329923fe7bfa7 db
    let a := AccountView.dataPtr d
    memcpy (a+12) (AccountView.keyPtr mint) 32
    memcpy (a+44) (AccountView.keyPtr vault) 32
    storeU8 a 76 vb
    storeU8 a 77 ab
    init ledger 0x9b8205a5585c3a7f lb
    memcpy (AccountView.dataPtr ledger+10) (AccountView.keyPtr d) 32

@[noinline] def domain (input : Ptr) : SolanaM Unit := do
  let (g,p,mint,d,auth,vault,ledger,token,sys,ix,pid) ← Input.parse9 input
  check (ix.len == 10)
  check ((← loadU64 ix.ptr 0) == 0xa5dbea3ff765b77c)
  collateral g p mint d auth vault ledger token sys pid ix.ptr

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  if n == 9 then
    domain input
    return ()
  if n == 3 then
    let (g,p,sys,ix,pid) ← Input.parse3 input
    check (ix.len == 8)
    check ((← loadU64 ix.ptr 0) == 0x5bca92866afce9bc)
    protocol g p sys pid
    return ()
  if n == 4 then
    let (g,d,a,sys,ix,pid) ← Input.parse4 input
    check (ix.len == 13)
    check ((← loadU64 ix.ptr 0) == 0x4403c0a468489b13)
    margin g d a sys pid ix.ptr
    return ()
  if n == 6 then
    let (g,p,d,m,a,sys,ix,pid) ← Input.parse6 input
    if ix.len == 13 then
      check ((← loadU64 ix.ptr 0) == 0x204371be35035da1)
      Govern.authority g p d pid
      listing g d m a sys pid ix.ptr
      return ()
    check (ix.len == 49)
    check ((← loadU64 ix.ptr 0) == 0xfdec21520f80eada)
    Govern.authority g p d pid
    grant g d m a sys pid ix.ptr
    return ()
  check (n == 5)
  let (g,p,d,a,sys,ix,pid) ← Input.parse5 input
  if ix.len == 10 then
    check ((← loadU64 ix.ptr 0) == 0x946ec909e75b83c8)
    isolated g p d a sys pid ix.ptr
    return ()
  if ix.len == 26 then
    check ((← loadU64 ix.ptr 0) == 0x54227b0d47555301)
    layout g p d a sys pid ix.ptr
    return ()
  check (ix.len == 40)
  check ((← loadU64 ix.ptr 0) == 0xd57e4b4233a2533e)
  Govern.authority g p d pid
  signing g d a sys pid ix.ptr

end Program.Create
