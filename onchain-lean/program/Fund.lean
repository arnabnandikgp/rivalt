import Wide

/-! Local reporter funding. Keep the signed fractional remainder and use
the original oracle and reporter clocks in the emitted receipt. -/
namespace Program.Fund
open LeanSVM Owner

@[noinline] def snapshot (domain market acc pid : Ptr) : SolanaM Unit := do
  Govern.record acc pid 243 0x0daa795200b17e82
  let a := AccountView.dataPtr acc
  let m := AccountView.dataPtr market
  requireKeyEq (a+11) (AccountView.keyPtr domain) 6004
  requireKeyEq (a+43) (AccountView.keyPtr market)
  SolanaM.require ((← loadU32 a 75) == (← loadU32 m 42) && (← loadU8 a 10) == 2) 6004
  check ((← loadU8 a 242) <= 1)
  let buf ← stackAlloc 112
  storeU64 buf 64 0x616e735f6b736972
  storeU8 buf 72 112
  seed buf 0 (buf+64) 9
  seed buf 16 (AccountView.dataPtr domain+10) 2
  seed buf 32 (m+42) 4
  seed buf 48 (a+9) 1
  Govern.checkAddress acc pid buf 4 (buf+80)

@[noinline] def accounts (m fund acc pid : Ptr) : SolanaM Unit := do
  Govern.record fund pid 283 0x70b07353a75d9d9c
  Govern.record acc pid 150 0x16d484f8fa36ccfb
  requireWritable acc
  let f := AccountView.dataPtr fund
  let x := AccountView.dataPtr acc
  requireKeyEq (f+10) (AccountView.keyPtr m)
  requireKeyEq (x+10) (AccountView.keyPtr m)
  check ((← loadU8 f 42) <= 1 && (← loadU32 f 63) <= 32)
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6363615f646e7566
  seed buf 0 (buf+48) 4
  seed buf 16 (AccountView.dataPtr m+42) 4
  seed buf 32 (f+9) 1
  Govern.checkAddress fund pid buf 3 (buf+56)
  seed buf 0 (buf+48) 8
  seed buf 32 (x+9) 1
  Govern.checkAddress acc pid buf 3 (buf+56)

@[noinline] def reporter (r d m role pid clock : Ptr) : SolanaM Unit := do
  requireNonDup r
  requireSigner r
  Govern.record role pid 88 0x9afdf9e918c5db2e 6001
  let a := AccountView.dataPtr role
  requireKeyEq (a+10) (AccountView.keyPtr d)
  requireKeyEq (a+42) (AccountView.keyPtr r) 6001
  let buf ← stackAlloc 136
  storeU64 buf 96 0x656c6f72
  seed buf 0 (buf+96) 4
  seed buf 16 (AccountView.dataPtr d+10) 2
  seed buf 32 (a+74) 4
  seed buf 48 (a+78) 1
  seed buf 64 (a+42) 32
  seed buf 80 (a+9) 1
  Govern.checkAddress role pid buf 6 (buf+104)
  let expiry ← loadU64 a 79
  SolanaM.require ((← loadU32 a 74) == (← loadU32 (AccountView.dataPtr m) 42) &&
    (← loadU8 a 78) == 1 && (← loadU8 a 87) == 1 &&
    expiry < 0x8000000000000000 && (← loadU64 clock 32) < expiry) 6001

@[inline] def seconds (f : Ptr) : SolanaM UInt64 := do
  return if (← loadU8 f 42) == 1 then 60 else 3600

@[inline] def mark (f : Ptr) : SolanaM Ptr := do
  let n := (← loadU32 f 63).toUInt64
  check (n <= 32)
  return f+67+4*n

@[inline] def bounded (v : Ptr) : SolanaM Bool := do
  return Activate.inRange (← loadU64 v 0) (← loadU64 v 8) 0x35c9adc5dea00000 0x36

@[noinline] def context (a f x : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 x 42) == (← loadU64 a 197)) 6031
  let stop ← loadU64 a 205
  SolanaM.require (stop >= (← seconds f) && stop < 0x8000000000000000 &&
    (← bounded (a+181))) 6010

-- Integral is signed. Bounds on both summands leave ample headroom
-- even at 3600 seconds of coverage at the maximum absolute rate.
@[noinline] def throughTime (x start time period out fault : Ptr) : SolanaM Unit := do
  let covered := (← loadU32 x 98).toUInt64
  if (← loadU64 x 50) == 0 then
    SolanaM.require (covered == 0 && (← Wide.zero (x+82))) fault
    Wide.set out 0 0
    storeU32 out 16 0
    return ()
  let last ← loadU64 x 58
  SolanaM.require (start <= last && last <= time && time-last <= 0xffffffff &&
    (← bounded (x+66)) && covered <= period) fault
  let hold : UInt64 := if period == 60 then 10 else 60
  let dt := if time-last < hold then time-last else hold
  let tmp ← stackAlloc 32
  Wide.scale tmp
  Wide.times tmp tmp covered
  Wide.abs (tmp+16) (x+82)
  SolanaM.require (!(← Wide.less tmp (tmp+16)) && covered+dt <= period) fault
  Wide.times tmp (x+66) dt
  Wide.add out tmp (x+82)
  storeU32 out 16 (covered+dt).toUInt32

@[inline] def fresh (slot time atSlot atTime slots duration : Ptr) : Bool :=
  slot <= atSlot && atSlot-slot <= slots && time <= atTime && atTime-time <= duration

@[inline] def signedLess (x y : UInt64) : Bool :=
  (x ^^^ 0x8000000000000000) < (y ^^^ 0x8000000000000000)

@[noinline] def report (m st a f x ix clock : Ptr) : SolanaM Unit := do
  let now ← loadU64 clock 32
  let slot ← loadU64 clock 0
  let seq ← loadU64 a 111
  SolanaM.require ((← loadU64 a 169) == (← loadU64 st 42) && seq > 0 &&
    (← pubkeyEq (a+79) (m+47))) 6018
  SolanaM.require ((← pubkeyEq (ix+48) (a+79)) && (← loadU64 ix 40) == seq &&
    (← loadU64 ix 80) == (← loadU64 f 55) && (← loadU64 ix 88) == (← loadU64 f 43) &&
    (← Create.nonzero (ix+136))) 6029
  let stop ← loadU64 a 205
  SolanaM.require (signedLess now stop) 6019
  context a f x
  let seen ← loadU64 ix 24
  let time ← loadU64 ix 32
  let published ← loadU64 a 119
  let pubTime ← loadU64 a 127
  let k ← mark f
  SolanaM.require (fresh seen time slot now 800 120 &&
    fresh published pubTime slot now 4000 600 && fresh published pubTime seen time 800 120 &&
    time >= stop-(← seconds f) && !(signedLess time (← loadU64 k 72)) &&
    seen >= (← loadU64 k 80)) 6030
  SolanaM.require ((← loadU64 ix 8) == (← loadU64 x 42) &&
    (← loadU64 ix 16) == (← loadU64 x 50) &&
    (!(← Create.nonzero (x+118)) || (seen > (← loadU64 x 102) &&
      signedLess (← loadU64 x 110) time))) 6031

@[noinline] def deviation (tmp mid amount cap : Ptr) : SolanaM Unit := do
  Wide.sub tmp amount mid
  Wide.abs tmp tmp
  Wide.times tmp tmp 10000
  SolanaM.require (!(← Wide.less cap tmp)) 6029

@[noinline] def premium (a f ix out : Ptr) : SolanaM Unit := do
  let price ← loadU64 a 135
  let target ← loadU64 f 43
  let lots ← loadU64 ix 96
  let bids ← loadU64 ix 104
  let asks ← loadU64 ix 112
  let bps := (← loadU16 f 53).toUInt64
  SolanaM.require ((← loadU64 a 143) == 0 && 0 < price && price <= 1000000000000000 &&
    0 < target && target <= 1000000000000000 && 0 < lots && lots <= 100000000 &&
    lots <= bids && bids <= 200000000 && lots <= asks && asks <= 200000000 && bps <= 10000) 6029
  let scratch ← stackAlloc 96
  let mid := out+32
  let amount := scratch
  let bid := scratch+16
  let ask := scratch+32
  let cap := scratch+48
  let delta := scratch+64
  let scale := scratch+80
  Wide.product amount target 1000000
  Wide.product mid price lots
  Wide.product delta price (lots-1)
  SolanaM.require (!(← Wide.less mid amount) && (← Wide.less delta amount)) 6029
  Wide.product bid (← loadU64 ix 120) 1000000
  Wide.product ask (← loadU64 ix 128) 1000000
  Wide.set amount lots 0
  Wide.product cap 1000000000000000 lots
  SolanaM.require (!(← Wide.less bid amount) && !(← Wide.less ask bid) && !(← Wide.less cap ask)) 6029
  Wide.times cap mid bps
  deviation delta mid bid cap
  deviation delta mid ask cap
  let negative ← Wide.less ask mid
  if negative then
    Wide.sub delta mid ask
  else
    if ← Wide.less mid bid then Wide.sub delta bid mid else Wide.set delta 0 0
  Wide.scale scale
  Wide.divide out (out+16) delta scale mid negative

@[noinline] def emitSample (r m a f x ix out : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 328
  let e := buf+16
  seed buf 0 e 305
  storeU64 e 0 0x4bd4e46358ca507f
  storeU8 e 8 7
  storeU32 e 9 (← loadU32 m 42)
  memcpy (e+13) (AccountView.keyPtr r) 32
  memcpy (e+45) (x+42) 16
  storeU64 e 61 (← loadU64 out 72)
  storeU64 e 69 (← loadU64 x 58)
  memcpy (e+77) (ix+24) 16
  memcpy (e+93) (ix+88) 16
  memcpy (e+109) (ix+120) 16
  memcpy (e+125) (ix+104) 16
  memcpy (e+141) (a+135) 16
  memcpy (e+157) (a+79) 40
  storeU64 e 197 (← loadU64 f 55)
  memcpy (e+205) (ix+136) 32
  memcpy (e+237) out 48
  storeU32 e 285 (← loadU32 x 98)
  memcpy (e+289) (x+82) 16
  sysLogData buf 1

@[noinline] def sample (r m a f x ix clock : Ptr) : SolanaM Unit := do
  let out ← stackAlloc 80
  premium a f ix out
  let now ← loadU64 clock 32
  storeU64 out 72 (← loadU64 clock 0)
  let period ← seconds f
  let start := (← loadU64 a 205)-period
  let seq ← loadU64 x 50
  SolanaM.require (start <= now && (seq == 0 || (← loadU64 x 58) < now) &&
    seq != 0xffffffffffffffff) 6031
  throughTime x start now period (out+48) 6031
  storeU64 x 50 (seq+1)
  storeU64 x 58 now
  Wide.copy (x+66) out
  Wide.copy (x+82) (out+48)
  storeU32 x 98 (← loadU32 out 64)
  memcpy (x+102) (ix+24) 16
  memcpy (x+118) (ix+136) 32
  emitSample r m a f x ix out

@[noinline] def sampleEntry (input : Ptr) : SolanaM Unit := do
  let (r,d,m,st,b,a,f,x,ix,pid) ← Input.parse8 input
  check (ix.len == 168)
  check ((← loadU64 ix.ptr 0) == 0x2d4b651970b192c8)
  Create.domainRecord d pid
  Observe.market d m st pid 6004
  snapshot d m a pid
  accounts m f x pid
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  reporter r d m b pid clock
  let md := AccountView.dataPtr m
  let ad := AccountView.dataPtr a
  let fd := AccountView.dataPtr f
  let xd := AccountView.dataPtr x
  report md (AccountView.dataPtr st) ad fd xd ix.ptr clock
  sample r md ad fd xd ix.ptr clock

-- The event buffer doubles as the staging area for the exact rate and
-- accumulated index. The old mark is copied before any carry-forward.
@[noinline] def increment (k e period cap : Ptr) : SolanaM Unit := do
  let scratch ← stackAlloc 80
  let num := scratch
  let hourly := scratch+16
  let bound := scratch+32
  let scaled := scratch+48
  let price := scratch+64
  let coverage := (← loadU32 e 124).toUInt64
  let value ← loadU64 k 0
  SolanaM.require (cap <= 10000 && (← loadU64 k 8) == 0 &&
    0 < value && value <= 1000000000000000) 6032
  Wide.abs num (e+128)
  Wide.scale hourly
  Wide.times hourly hourly (8*coverage)
  Wide.times bound hourly cap
  Wide.times scaled num 10000
  if ← Wide.less bound scaled then
    Wide.set num cap 0
    Wide.set hourly 10000 0
  Wide.times num num period
  Wide.times (e+192) hourly 3600
  Wide.product price value 1000000
  Wide.divide (e+160) (e+176) num price (e+192) (← Wide.sign (e+128))

@[noinline] def reason (k stop period covered : Ptr) : SolanaM UInt64 := do
  if 5*covered < 4*period then return 1
  let published ← loadU64 k 16
  let accepted ← loadU64 k 24
  if (← Wide.zero k) || (← Wide.sign k) || published > accepted ||
      accepted > stop || stop-published > 600 then return 2
  return 0

@[noinline] def decideEpoch (f x stop now e : Ptr) : SolanaM Unit := do
  let period ← seconds f
  let cap ← loadU16 f 51
  let k ← mark f
  SolanaM.require (now < 0x8000000000000000 && now >= stop) 6032
  let tmp ← stackAlloc 24
  throughTime x (stop-period) stop period tmp 6032
  let covered ← loadU32 tmp 16
  let why ← reason k stop period covered.toUInt64
  storeU8 e 45 why.toUInt8
  Wide.copy (e+46) k
  Wide.copy (e+62) (k+16)
  Wide.copy (e+78) (k+32)
  Wide.copy (e+94) (k+48)
  storeU64 e 110 (← loadU64 k 64)
  storeU32 e 118 period.toUInt32
  storeU16 e 122 cap
  storeU32 e 124 covered
  Wide.copy (e+128) tmp
  if why == 0 then
    increment k e period cap.toUInt64
  else
    let grace : UInt64 := if period == 60 then 10 else 120
    SolanaM.require (stop+grace < 0x8000000000000000) 6010
    SolanaM.require (now >= stop+grace) 6032
    Wide.set (e+160) 0 0
    Wide.set (e+176) 0 0
    Wide.set (e+192) 1 0

@[noinline] def carry (a f next : Ptr) : SolanaM Unit := do
  let k ← mark f
  let accepted ← loadU64 k 72
  if (← loadU64 a 111) > 0 && !(signedLess next accepted) then
    Wide.copy k (a+135)
    storeU64 k 16 (← loadU64 a 127)
    storeU64 k 24 accepted
    Wide.copy (k+32) (a+79)
    Wide.copy (k+48) (a+95)
    storeU64 k 64 (← loadU64 a 111)

@[noinline] def finish (m a f x epoch : Ptr) : SolanaM Unit := do
  context a f x
  SolanaM.require ((← loadU64 a 197) == epoch) 6031
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  let now ← loadU64 clock 32
  let stop ← loadU64 a 205
  let buf ← stackAlloc 256
  let e := buf+16
  seed buf 0 e 240
  storeU64 e 0 0x5df1e20ed95e4f86
  storeU8 e 8 7
  storeU32 e 9 (← loadU32 m 42)
  storeU64 e 13 epoch
  storeU64 e 21 stop
  storeU64 e 29 (← loadU64 clock 0)
  storeU64 e 37 now
  decideEpoch f x stop now e
  Wide.copy (e+144) (a+181)
  Wide.add (e+208) (e+144) (e+160)
  SolanaM.require ((← bounded (e+208))) 6032
  let next := stop+(← seconds f)
  SolanaM.require (next < 0x8000000000000000 && epoch != 0xffffffffffffffff) 6010
  storeU64 e 224 next
  storeU64 x 42 (epoch+1)
  Wide.set (x+50) 0 0
  Wide.set (x+66) 0 0
  Wide.set (x+82) 0 0
  storeU32 x 98 0
  Wide.copy (a+181) (e+208)
  storeU64 a 197 (epoch+1)
  storeU64 a 205 next
  Owner.bump a 230
  storeU64 e 232 (← loadU64 a 230)
  sysLogData buf 1
  carry a f next

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  if n == 8 then
    sampleEntry input
    return ()
  check (n == 5)
  let (d,m,a,f,x,ix,pid) ← Input.parse5 input
  check (ix.len == 16)
  check ((← loadU64 ix.ptr 0) == 0x5a95e03abfb85181)
  Create.domainRecord d pid
  Create.marketRecord m pid
  requireKeyEq (AccountView.dataPtr m+10) (AccountView.keyPtr d)
  snapshot d m a pid
  accounts m f x pid
  requireWritable a
  requireWritable f
  finish (AccountView.dataPtr m) (AccountView.dataPtr a) (AccountView.dataPtr f)
    (AccountView.dataPtr x) (← loadU64 ix.ptr 8)

end Program.Fund
