import Tick

/-! Local schema-7 release from isolated collateral to its owner margin. -/
namespace Program.Release
open LeanSVM Owner

@[noinline] def records (position layout rec domain pid : Ptr) : SolanaM Unit := do
  Register.layout layout pid
  let a := AccountView.dataPtr layout
  let p := AccountView.dataPtr position
  requireKeyEq (a+10) (AccountView.keyPtr domain)
  SolanaM.require ((← loadU32 a 42) == (← loadU32 p 53)) 6021
  Govern.record rec pid 124 0xa82d6fe0ceb6c985 6023
  requireWritable rec
  let r := AccountView.dataPtr rec
  let buf ← stackAlloc 88
  storeU32 buf 48 0x63657865
  seed buf 0 (buf+48) 4
  seed buf 16 (AccountView.keyPtr position) 32
  seed buf 32 (r+9) 1
  Govern.checkAddress rec pid buf 3 (buf+56)
  requireKeyEq (r+10) (AccountView.keyPtr position) 6023
  requireKeyEq (r+42) (AccountView.keyPtr domain)
  SolanaM.require ((← loadU8 r 74) == 0 && (← loadU32 r 75) == (← loadU32 p 53) &&
    (← loadU16 r 79) < (← loadU16 a 54)) 6023

@[noinline] def changed (ctx r : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 256
  let e := buf+16
  storeU64 e 0 0x69ba7d4503072022
  storeU8 e 8 7
  memcpy (e+9) (r+42) 32
  memcpy (e+41) (r+75) 6
  memcpy (e+47) (r+10) 32
  storeU64 e 79 (← loadU64 r 108)
  storeU64 buf 0 e
  -- Release changes cash and claims. Quantity and order state do not change.
  let indexed := (← loadU8 ctx 240) == 1
  SolanaM.require (indexed == ((← loadU8 ctx 328) == 1)) 6023
  if indexed then
    memcpy (e+87) (ctx+240) 75
    memcpy (e+162) (ctx+328) 75
    storeU64 buf 8 237
  else
    storeU16 e 87 0
    storeU64 buf 8 89
  sysLogData buf 1

@[noinline] def settle (ctx p r a n : Ptr) : SolanaM UInt64 := do
  let slot := p+53
  Collect.prepare ctx slot (ctx+160)
  Tick.before ctx r p a
  let available ← Collect.admit ctx (← loadU64 p 45) (← loadU64 p 137) n
  let left := available - n
  Tick.after ctx r p a left
  return left

@[inline] def accounts (owner domain margin position layout rec ledger pid : Ptr) : SolanaM Unit := do
  requireNonDup owner
  requireSigner owner
  Create.domainRecord domain pid
  requireMargin owner margin pid 6006
  let m := AccountView.dataPtr margin
  requireKeyEq (m+10) (AccountView.keyPtr domain)
  requirePosition margin position pid
  records position layout rec domain pid
  Cash.ledgerRecord ledger domain pid

@[inline] def run (domain margin position layout rec ledger pid n count extra : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr margin
  let p := AccountView.dataPtr position
  let a := AccountView.dataPtr layout
  let r := AccountView.dataPtr rec
  let l := AccountView.dataPtr ledger
  let ctx ← stackAlloc 432
  storeU64 ctx 0 pid
  storeU64 ctx 8 domain
  storeU64 ctx 16 (AccountView.keyPtr position)
  Collect.start ctx (← AccountView.nextCursor ledger) (count-7)
  let left ← settle ctx p r a n
  let dest ← loadU64 m 83
  SolanaM.require (dest <= 1000000000000000-n) 6009
  Collect.applyRow ctx (p+53) (ctx+160) l
  Collect.finish ctx
  if extra == 0 then
    Tick.migrate ctx a r
    bump r 108
    changed ctx r
    storeU64 p 45 left
    storeU64 m 83 (dest+n)
    bump m 101
    if (← loadU64 ctx 144) != 0 then bump l 68
    Owner.emit margin position margin n 2
  else
    SolanaM.require false 6028

/-- Exact-width component used by the collection and tick proofs. -/
def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (7 <= count && count <= 71) 6011
  let (owner,domain,margin,position,layout,rec,ledger,ix,pid) ← Input.parse7 input
  check (ix.len == 16 && (← loadU64 ix.ptr 0) == 0x65a1a8250e4c6bf9)
  let n ← loadU64 ix.ptr 8
  accounts owner domain margin position layout rec ledger pid
  run domain margin position layout rec ledger pid n count 0

end Program.Release
