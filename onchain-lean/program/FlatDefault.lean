import FlatDefaultPlan

/-! Schema-7 local-unified, one flat isolated obligation. Physical reserves
are drawn gross. Any complete refund atoms return to that same source. -/
namespace Program.FlatDefault
open LeanSVM Owner FlatDefaultPlan
open AccountView (keyPtr dataPtr nextCursor)

@[inline] def pay (m i mint a v w tok n : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 72
  storeU64 buf 0 0x687475615f736e69
  let seeds ← CPI.writePdaSignerSeeds3 (buf+8) buf 8 (dataPtr m+42) 4 (dataPtr i+75) 1
  Cash.issue tok v mint w a n seeds 1

@[noinline] def balances (v w source custody : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 (dataPtr v) 64) == source &&
    (← loadU64 (dataPtr w) 64) == custody) 6013

@[inline] def movement (d m i mint a v x w tok n refund : Ptr) : SolanaM Unit := do
  let source ← loadU64 (dataPtr v) 64
  let custody ← loadU64 (dataPtr w) 64
  pay m i mint a v w tok n
  balances v w (source-n) (custody+n)
  if refund != 0 then
    Cash.pay tok w mint v x refund (dataPtr d)
    balances v w (source-n+refund) (custody+n-refund)

@[noinline] def fits (dst x a : Ptr) : SolanaM Unit := do
  let y ← loadU64 dst 0
  let b ← loadU64 dst 8
  let c := if x+y < x then 1 else 0
  SolanaM.require (a <= 0xffffffffffffffff-b && c <= 0xffffffffffffffff-b-a) 6010

@[noinline] def plus (dst x a : Ptr) : SolanaM Unit := do
  let y ← loadU64 dst 0
  let b ← loadU64 dst 8
  storeU64 dst 0 (loSum x y)
  storeU64 dst 8 (hiSum x a y b)

@[noinline] def room (i j n refund lo hi : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 i 84) != 0xffffffffffffffff &&
    (← loadU64 j 196) != 0xffffffffffffffff) 6010
  fits (j+148) n 0
  fits (j+164) refund 0
  fits (j+180) lo hi

@[noinline] def counters (ma r l pool total net : Ptr) : SolanaM Unit := do
  SolanaM.require (total+net <= Cash.cap) 6013
  SolanaM.require ((← loadU64 r 108) != 0xffffffffffffffff &&
    (← loadU64 ma 101) != 0xffffffffffffffff && (← loadU64 pool 80) != 0xffffffffffffffff &&
    (← loadU64 l 68) != 0xffffffffffffffff) 6010

@[inline] def step (a off : Ptr) : SolanaM Unit := do
  storeU64 a off ((← loadU64 a off)+1)

@[noinline] def charge (j epoch gross pending : Ptr) : SolanaM Unit := do
  storeU64 j 116 epoch
  storeU64 j 124 gross
  storeU64 j 132 pending
  storeU64 j 140 0

@[noinline] def totals (j n refund lo hi : Ptr) : SolanaM Unit := do
  plus (j+148) n 0
  plus (j+164) refund 0
  plus (j+180) lo hi
  step j 196

@[noinline] def adjust (i l net : Ptr) : SolanaM Unit := do
  storeU64 i 76 ((← loadU64 i 76)-net)
  step i 84
  storeU64 l 60 ((← loadU64 l 60)+net)
  step l 68

@[noinline] def clear (ma ip r : Ptr) : SolanaM Unit := do
  storeU64 ip 97 0
  storeU64 ip 105 0
  storeU64 ip 113 0
  storeU64 ip 121 0
  step r 108
  step ma 101

@[noinline] def available (pool lo hi : Ptr) : SolanaM Unit := do
  plus (pool+48) lo hi
  step pool 80

@[noinline] def eventStart (e d m ip r j : Ptr) : SolanaM Unit := do
  storeU64 e 0 0xc3ec148f4c42569a
  storeU8 e 8 7
  memcpy (e+9) (keyPtr d) 32
  memcpy (e+41) (dataPtr m+42) 4
  memcpy (e+53) (dataPtr ip+129) 8
  memcpy (e+61) (keyPtr ip) 32
  memcpy (e+93) (dataPtr r+108) 8
  memcpy (e+101) (dataPtr j+116) 8

@[noinline] def eventAmounts (e v w n refund lo hi : Ptr) : SolanaM Unit := do
  memcpy (e+109) (keyPtr v) 32
  memcpy (e+141) (keyPtr w) 32
  storeU64 e 173 n
  storeU64 e 181 refund
  storeU64 e 189 lo
  storeU64 e 197 hi

@[noinline] def eventEnd (e i v w pool j : Ptr) : SolanaM Unit := do
  memcpy (e+205) (dataPtr j+132) 16
  memcpy (e+221) (dataPtr pool+48) 16
  memcpy (e+237) (dataPtr v+64) 8
  memcpy (e+245) (dataPtr w+64) 8
  memcpy (e+253) (dataPtr i+76) 8
  memcpy (e+261) (dataPtr j+124) 8
  memcpy (e+269) (dataPtr j+196) 8

@[inline] def event (d m risk ip r i v w pool j n refund lo hi : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 296
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 277
  eventStart e d m ip r j
  memcpy (e+45) (dataPtr risk+222) 8
  eventAmounts e v w n refund lo hi
  eventEnd e i v w pool j
  sysLogData buf 1

@[inline] def settle (d m st risk ma ip layout r i mint a v l x w pool j tok ix : Ptr) :
    SolanaM Unit := do
  identity (dataPtr risk) (dataPtr ip) (dataPtr r) ix
  empty (dataPtr ip)
  let u ← loadU64 (dataPtr ip) 97
  let h ← loadU64 (dataPtr ip) 105
  let z ← loadU64 (dataPtr ip) 113
  let k ← loadU64 (dataPtr ip) 121
  valid u h z k
  member (dataPtr layout) (dataPtr r)
  current (dataPtr st) (dataPtr risk)
  let lo := loFace u z
  let hi := hiFace u h z k
  SolanaM.require (hi < 0x8000000000000000 && (lo != 0 || hi != 0)) 6033
  let total ← backing (dataPtr l) (dataPtr pool) (dataPtr j) (dataPtr w)
  SolanaM.require (limited lo hi) 6037
  let n := draw lo hi
  let gross ← budget (dataPtr risk) (dataPtr i) (dataPtr v) (dataPtr j) n
  capacity (dataPtr pool) (dataPtr j) (dataPtr w) n
  let remainder := owed lo hi (← loadU64 (dataPtr j) 132)
  let refund := remainder / scale
  movement d m i mint a v x w tok n refund
  room (dataPtr i) (dataPtr j) n refund lo hi
  counters (dataPtr ma) (dataPtr r) (dataPtr l) (dataPtr pool) total (n-refund)
  charge (dataPtr j) (← loadU64 (dataPtr risk) 197) gross (remainder % scale)
  totals (dataPtr j) n refund lo hi
  adjust (dataPtr i) (dataPtr l) (n-refund)
  clear (dataPtr ma) (dataPtr ip) (dataPtr r)
  available (dataPtr pool) lo hi
  event d m risk ip r i v w pool j n refund lo hi

@[noinline] def parse (input pid ix : Ptr) : SolanaM Unit := do
  let d := Input.firstAccount input
  let m ← nextCursor d
  let st ← nextCursor m
  let risk ← nextCursor st
  let ma ← nextCursor risk
  let ip ← nextCursor ma
  let layout ← nextCursor ip
  let r ← nextCursor layout
  let i ← nextCursor r
  let mint ← nextCursor i
  let a ← nextCursor mint
  let v ← nextCursor a
  let l ← nextCursor v
  let x ← nextCursor l
  let w ← nextCursor x
  let pool ← nextCursor w
  let j ← nextCursor pool
  let e ← nextCursor j
  let tok ← nextCursor e
  FlatDefaultAccounts.prepare d m st risk ma ip layout r i mint a v l x w pool j e tok pid ix
  settle d m st risk ma ip layout r i mint a v l x w pool j tok ix

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  SolanaM.require ((← rawLoadU64 (after+8)) == 0x5d7c4cc8b838c073) Err.invalidInstructionData
  SolanaM.require (count >= 19) Err.notEnoughAccountKeys
  SolanaM.require (len >= 32) Err.invalidInstructionData
  SolanaM.require (count == 19) 6000
  parse input (after+8+len) (after+8)

end Program.FlatDefault
