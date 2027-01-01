import LaneCashRisk

namespace Program.LaneCashPool
open LeanSVM Owner

@[noinline] def ledger (ctx : Ptr) : SolanaM Ptr := do
  let domain ← loadU64 ctx 8
  let buf ← stackAlloc 96
  storeU64 buf 48 0x68736163
  seed buf 0 (buf+48) 4
  seed buf 16 (AccountView.dataPtr domain+10) 2
  seed buf 32 (buf+52) 2
  let pid ← loadU64 ctx 0
  check ((← tryFindProgramAddress buf 3 pid (buf+56) (buf+88)) == 0)
  let n ← loadU64 ctx 24
  let start ← loadU64 ctx 152
  let left ← Collect.seek start (buf+56) n
  SolanaM.require (left > 0 && left <= n) 6013
  let i := n-left
  storeU64 ctx 32 ((← loadU64 ctx 32) ||| (1 <<< i))
  let acc ← inputAddr (← Input.skipAccounts start i) 164
  requireWritable acc 6028
  Govern.record acc pid 76 0x9b8205a5585c3a7f 6013
  let l := AccountView.dataPtr acc
  requireKeyEq (l+10) (AccountView.keyPtr domain) 6013
  SolanaM.require ((← loadU16 l 42) == 0) 6013
  return l

/-- A positive pool credit always advances both revisions, including
the case where the entire payment came from a funded remainder. -/
@[noinline] def post (ctx p : Ptr) : SolanaM Ptr := do
  if ← Wide.zero (ctx+208) then return 0
  let l ← ledger ctx
  let pool ← Collect.shard ctx (p+53)
  let atoms ← loadU64 ctx 144
  let active ← loadU64 l 44
  let fees ← loadU64 l 52
  let settlement ← loadU64 l 60
  SolanaM.require (atoms <= active && active <= 1000000000000000 &&
    fees <= 1000000000000000-active && settlement <= 1000000000000000-active-fees) 6013
  storeU64 l 44 (active-atoms)
  storeU64 l 60 (settlement+atoms)
  Wide.add (pool+48) (pool+48) (ctx+208)
  Wide.add (pool+64) (pool+64) (ctx+224)
  SolanaM.require (!(← Wide.less (pool+48) (ctx+208)) && !(← Wide.less (pool+64) (ctx+224))) 6010
  bump pool 80
  bump l 68
  return ← loadU64 pool 80

@[noinline] def changed (ctx p : Ptr) : SolanaM Bool := do
  return (← loadU64 p 81) != (← loadU64 ctx 160) ||
    (← loadU64 p 89) != (← loadU64 ctx 168) ||
    (← loadU64 p 97) != (← loadU64 ctx 176) ||
    (← loadU64 p 105) != (← loadU64 ctx 184) ||
    (← loadU64 p 113) != (← loadU64 ctx 192) ||
    (← loadU64 p 121) != (← loadU64 ctx 200)

@[noinline] def claim (ctx m p r revision : Ptr) : SolanaM Unit := do
  let seq ← loadU64 r 108
  SolanaM.require (seq != 0xffffffffffffffff) 6010
  let buf ← stackAlloc 296
  let e := buf+16
  storeU64 buf 0 e
  storeU64 e 0 0xc3e3eed42e60b717
  storeU8 e 8 7
  memcpy (e+9) (m+10) 32
  memcpy (e+41) (p+53) 4
  memcpy (e+45) (← loadU64 ctx 16) 32
  memcpy (e+77) (m+42) 32
  storeU64 e 109 (seq+1)
  storeU64 e 117 (← loadU64 p 129)
  storeU64 e 125 (← loadU64 p 57)
  memcpy (e+133) (ctx+432) 32
  memcpy (e+165) (p+65) 16
  memcpy (e+181) (ctx+160) 48
  storeU64 e 229 (← loadU64 p 45)
  memcpy (e+237) (ctx+208) 32
  if revision == 0 then
    storeU8 e 269 0
    storeU64 buf 8 270
  else
    storeU8 e 269 1
    storeU64 e 270 revision
    storeU64 buf 8 278
  sysLogData buf 1

@[noinline] def fraction (ctx p r prior : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 128
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 109
  storeU64 e 0 0xa3f2429e47630d21
  storeU8 e 8 7
  memcpy (e+9) (r+42) 32
  memcpy (e+41) (← loadU64 ctx 16) 32
  memcpy (e+73) (p+53) 4
  storeU64 e 77 (← loadU64 p 129)
  storeU64 e 85 prior
  storeU64 e 93 (← loadU64 p 149)
  storeU64 e 101 (← loadU64 r 108)
  sysLogData buf 1

end Program.LaneCashPool
