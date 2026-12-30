import Collect

/-! Signed local schema-7 cash adapter. Both directions call classic SPL Token.
The vault and wallet must be distinct, ordinary initialized token accounts. -/
namespace Program.Cash
open LeanSVM Program.Owner

@[noinline] def ledgerRecord (ledger domain pid : Ptr) : SolanaM Unit := do
  Govern.record ledger pid 76 0x9b8205a5585c3a7f
  requireWritable ledger
  let l := AccountView.dataPtr ledger
  requireKeyEq (l+10) (AccountView.keyPtr domain)
  check ((← loadU16 l 42) == 0)
  let buf ← stackAlloc 104
  storeU32 buf 64 0x68736163
  seed buf 0 (buf+64) 4
  seed buf 16 (AccountView.dataPtr domain+10) 2
  seed buf 32 (l+42) 2
  seed buf 48 (l+9) 1
  Govern.checkAddress ledger pid buf 4 (buf+72)

@[noinline] def vaultKeys (auth vault mint pid d : Ptr) : SolanaM Unit := do
  requireNonDup auth
  requireKeyEq (d+12) (AccountView.keyPtr mint)
  requireKeyEq (d+44) (AccountView.keyPtr vault)
  let buf ← stackAlloc 128
  storeU64 buf 80 0x75615f746c756176
  storeU16 buf 88 0x6874
  storeU16 buf 90 0
  seed buf 0 (buf+80) 10
  seed buf 16 (d+10) 2
  seed buf 32 (buf+90) 2
  seed buf 48 (d+77) 1
  Govern.checkAddress auth pid buf 4 (buf+96)
  seed buf 0 (buf+80) 5
  seed buf 48 (AccountView.keyPtr mint) 32
  seed buf 64 (d+76) 1
  Govern.checkAddress vault pid buf 5 (buf+96)

@[noinline] def tokenRecord (acc token mint authority : Ptr) : SolanaM Unit := do
  requireNonDup acc
  requireWritable acc
  requireKeyEq (AccountView.ownerPtr acc) (AccountView.keyPtr token)
  check ((← AccountView.dataLen acc) == 165)
  let data := AccountView.dataPtr acc
  requireKeyEq data (AccountView.keyPtr mint)
  requireKeyEq (data+32) (AccountView.keyPtr authority)
  check ((← loadU8 data 108) == 1)

@[noinline] def classic (token mint : Ptr) : SolanaM Unit := do
  requireNonDup token
  CPI.checkTokenProg token
  check (← AccountView.isExecutable token)
  requireNonDup mint
  requireKeyEq (AccountView.ownerPtr mint) (AccountView.keyPtr token)
  check ((← AccountView.dataLen mint) == 82)
  let p := AccountView.dataPtr mint
  check ((← loadU8 p 44) == 6 && (← loadU8 p 45) == 1)

open LeanSVM.CPI in
@[inline] def issue (token source mint dest authority : AccountView)
    (amount group count : UInt64) : SolanaM Unit := do
  let buf ← stackAlloc 344
  let metas := buf + 40
  let infos := buf + 104
  let data := buf + 328
  storeU8 data 0 12
  storeU64 data 1 amount
  storeU8 data 9 6
  writeMeta metas source 1 0
  writeMeta (metas+16) mint 0 0
  writeMeta (metas+32) dest 1 0
  writeMeta (metas+48) authority 0 1
  writeAccountInfo infos source
  writeAccountInfo (infos+56) mint
  writeAccountInfo (infos+112) dest
  writeAccountInfo (infos+168) authority
  writeInstruction buf (AccountView.keyPtr token) metas 4 data 10
  let rc ← sysInvokeSignedC buf infos 4 group count
  SolanaM.require (rc == 0) rc

@[inline] def pay (token vault mint wallet auth : AccountView)
    (amount d : UInt64) : SolanaM Unit := do
  let buf ← stackAlloc 96
  storeU64 buf 0 0x75615f746c756176
  storeU16 buf 8 0x6874
  storeU16 buf 10 0
  let seeds ← CPI.writePdaSignerSeeds4 (buf+16) buf 10 (d+10) 2 (buf+10) 2 (d+77) 1
  issue token vault mint wallet auth amount seeds 1

@[noinline] def movement (ma src dst : AccountView) (n kind : UInt64) : SolanaM Unit := do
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
  let a := if ma == src then 83 else 64
  let b := if ma == dst then 83 else 64
  storeU64 e 162 (← loadU64 (AccountView.dataPtr src) a)
  storeU64 e 170 (← loadU64 (AccountView.dataPtr dst) b)
  sysLogData buf 1

abbrev cap : UInt64 := 1000000000000000

@[noinline] def admit (m l v n : UInt64) (withdraw : Bool) : SolanaM Unit := do
  SolanaM.require (n > 0 && n <= cap) 6009
  let cash ← loadU64 m 83
  let active ← loadU64 l 44
  let fees ← loadU64 l 52
  let pool ← loadU64 l 60
  let physical ← loadU64 v 64
  SolanaM.require (active <= cap && fees <= cap - active && pool <= cap - active - fees &&
    active + fees + pool <= physical) 6013
  SolanaM.require (cash <= active) 6009
  if withdraw then
    SolanaM.require (n <= cash) 6009
  else
    SolanaM.require (n <= cap - active && n <= 0xffffffffffffffff - physical) 6009
    SolanaM.require (n <= cap - active - fees - pool) 6013

@[noinline] def commit (margin l v delta expected : UInt64) : SolanaM Unit := do
  let m := AccountView.dataPtr margin
  SolanaM.require ((← loadU64 v 64) == expected) 6013
  storeU64 l 44 ((← loadU64 l 44) + delta)
  storeU64 m 83 ((← loadU64 m 83) + delta)
  bump l 68
  bump m 101

/-! The profile checks whether the margin is clear before considering
remaining accounts. A supplied witness cannot select the portfolio path. -/
@[noinline] def flatLeg (p : Ptr) : SolanaM UInt64 := do
  return if (← loadU64 p 4) == 0 && (← loadU64 p 12) == 0 &&
    (← loadU64 p 20) == 0 && (← loadU64 p 28) == 0 && (← loadU64 p 36) == 0 &&
    (← loadU64 p 44) == 0 && (← loadU64 p 52) == 0 && (← loadU64 p 60) == 0 &&
    (← loadU64 p 68) == 0 && (← loadU64 p 84) == 0 && (← loadU32 p 92) == 0 then 1 else 0

@[noinline] def flatBlock (p n i : Ptr) : SolanaM UInt64 := do
  if n <= i then return 1
  if (← flatLeg p) == 0 then return 0
  if n <= i+1 then return 1
  if (← flatLeg (p+96)) == 0 then return 0
  if n <= i+2 then return 1
  if (← flatLeg (p+192)) == 0 then return 0
  if n <= i+3 then return 1
  flatLeg (p+288)

@[noinline] def flat (m n : Ptr) : SolanaM UInt64 := do
  if (← loadU64 m 91) != 0 then return 0
  if (← flatBlock (m+154) n 0) == 0 then return 0
  if (← flatBlock (m+538) n 4) == 0 then return 0
  if (← flatBlock (m+922) n 8) == 0 then return 0
  flatBlock (m+1306) n 12

@[inline] def accounts (owner domain margin ledger mint auth vault wallet token pid : Ptr) : SolanaM Unit := do
  requireNonDup owner
  requireSigner owner
  Create.domainRecord domain pid
  requireMargin owner margin pid 6005
  let d := AccountView.dataPtr domain
  let m := AccountView.dataPtr margin
  requireKeyEq (m+10) (AccountView.keyPtr domain)
  ledgerRecord ledger domain pid
  classic token mint
  tokenRecord vault token mint auth
  tokenRecord wallet token mint owner
  vaultKeys auth vault mint pid d

@[inline] def move (owner domain margin ledger mint auth vault wallet token pid n count : Ptr)
    (withdraw : Bool) (extra : Ptr := 0) : SolanaM Unit := do
  let d := AccountView.dataPtr domain
  let m := AccountView.dataPtr margin
  let l := AccountView.dataPtr ledger
  let v := AccountView.dataPtr vault
  if withdraw then
    let slots := (← loadU32 m 150).toUInt64
    SolanaM.require ((← loadU64 m (154 + slots * 96)) == 0) 6042
    if (← flat m slots) == 1 then
      SolanaM.require (count == 9) 6000
    else
      let ctx ← stackAlloc 1440
      storeU64 ctx 0 pid
      storeU64 ctx 8 domain
      storeU64 ctx 16 (AccountView.keyPtr margin)
      Collect.start ctx (← AccountView.nextCursor token) (count-9)
      Collect.cross ctx m l n slots
  else
    SolanaM.require (count == 9) 6000
  -- Prefix aliases are surplus. Preserve provisional collection events
  -- before refusing, and never include them in the token call.
  if extra == 0 then
    admit m l v n withdraw
    let old ← loadU64 v 64
    if withdraw then
      pay token vault mint wallet auth n d
    else
      issue token wallet mint vault owner n 0 0
    tokenRecord vault token mint auth
    tokenRecord wallet token mint owner
    if withdraw then
      commit margin l v (0 - n) (old - n)
      movement margin margin wallet n 1
    else
      commit margin l v n (old + n)
      movement margin wallet margin n 0
  else
    SolanaM.require false 6028

/-- The original exact-width component is retained for the direct and
occupied receipts. CashSigned selects the complete signed entry. -/
def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  check (count >= 9 && count <= 73)
  let (owner,domain,margin,ledger,mint,auth,vault,wallet,token,ix,pid) ← Input.parse9 input
  check (ix.len == 16)
  let tag ← loadU64 ix.ptr 0
  let withdraw := tag == 0x22a16d949c4612b7
  check (withdraw || tag == 0xb6f2e15289c623f2)
  let n ← loadU64 ix.ptr 8
  accounts owner domain margin ledger mint auth vault wallet token pid
  move owner domain margin ledger mint auth vault wallet token pid n count withdraw

end Program.Cash
