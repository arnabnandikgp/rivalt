import Create

/-! Risk observations and funding setup on the schema-7 local oracle profile. -/
namespace Program.Observe
open LeanSVM Owner

@[noinline] def market (d m st pid code : Ptr) : SolanaM Unit := do
  Create.marketRecord m pid
  requireKeyEq (AccountView.dataPtr m+10) (AccountView.keyPtr d)
  Govern.record st pid 51 0xc2a4605fd77b7d00 code
  let s := AccountView.dataPtr st
  requireKeyEq (s+10) (AccountView.keyPtr m)
  let buf ← stackAlloc 88
  storeU64 buf 48 0x65746174736d
  seed buf 0 (buf+48) 6
  seed buf 16 (AccountView.dataPtr m+42) 4
  seed buf 32 (s+9) 1
  Govern.checkAddress st pid buf 3 (buf+56)

@[noinline] def boundary (now period : UInt64) : SolanaM UInt64 := do
  check (period == 60 || period == 3600)
  let next := now + (period - now % period)
  SolanaM.require (next < 0x8000000000000000 && next > now) 6010
  return next

@[inline] def openRisk (g d m dst sys pid : Ptr) : SolanaM UInt8 := do
  Create.fresh g dst sys
  let buf ← stackAlloc 160
  let md := AccountView.dataPtr m
  storeU64 buf 145 0x616e735f6b736972
  storeU8 buf 153 112
  seed buf 0 (buf+145) 9
  seed buf 16 (AccountView.dataPtr d+10) 2
  seed buf 32 (md+42) 4
  let bump ← Create.find dst pid buf 3
  Create.invoke g dst sys pid 243 buf
  return bump

@[inline] def saveRisk (d m st dst : Ptr) (confidence : UInt16) (bump : UInt8) : SolanaM Unit := do
  let md := AccountView.dataPtr m
  let state := AccountView.dataPtr st
  SolanaM.require ((← loadU8 state 50) == 0 && (← Create.nonzero (md+47)) &&
    confidence < 10000) 6007
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  let now ← loadU64 clock 32
  SolanaM.require (now < 0x8000000000000000) 6018
  let next ← boundary now 3600
  Create.init dst 0x0daa795200b17e82 bump
  let a := AccountView.dataPtr dst
  storeU8 a 10 1
  memcpy (a+11) (AccountView.keyPtr d) 32
  memcpy (a+43) (AccountView.keyPtr m) 32
  storeU32 a 75 (← loadU32 md 42)
  storeU16 a 167 confidence
  storeU64 a 169 (← loadU64 state 42)
  storeU64 a 205 next
  storeU64 a 214 1

@[inline] def risk (g d m st dst sys pid : Ptr) (confidence : UInt16) : SolanaM Unit := do
  let bump ← openRisk g d m dst sys pid
  saveRisk d m st dst confidence bump

@[noinline] def createFund (g m dst sys pid : Ptr) (acc : Bool) : SolanaM Unit := do
  Create.fresh g dst sys
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6363615f646e7566
  seed buf 0 (buf+145) (if acc then 8 else 4)
  seed buf 16 (AccountView.dataPtr m+42) 4
  let bump ← Create.find dst pid buf 2
  if acc then
    Create.invoke g dst sys pid 150 buf
    Create.init dst 0x16d484f8fa36ccfb bump
  else
    Create.invoke g dst sys pid 283 buf
    Create.init dst 0x70b07353a75d9d9c bump
  memcpy (AccountView.dataPtr dst+10) (AccountView.keyPtr m) 32

@[noinline] def ascending (p n i : Ptr) : SolanaM Unit := do
  if n <= i+1 then return ()
  SolanaM.require ((← loadU32 p 0) < (← loadU32 p 4)) 6029
  if n <= i+2 then return ()
  SolanaM.require ((← loadU32 p 4) < (← loadU32 p 8)) 6029
  if n <= i+3 then return ()
  SolanaM.require ((← loadU32 p 8) < (← loadU32 p 12)) 6029
  if n <= i+4 then return ()
  SolanaM.require ((← loadU32 p 12) < (← loadU32 p 16)) 6029

@[noinline] def params (ix n : Ptr) : SolanaM Unit := do
  let impact ← loadU64 ix 9
  SolanaM.require (impact > 0 && impact <= 1000000000000000 &&
    (← loadU16 ix 17) <= 10000 && (← loadU16 ix 19) <= 10000 &&
    (← loadU64 ix 21) > 0 && 0 < n && n <= 32) 6029
  ascending (ix+33) n 0
  ascending (ix+49) n 4
  ascending (ix+65) n 8
  ascending (ix+81) n 12
  ascending (ix+97) n 16
  ascending (ix+113) n 20
  ascending (ix+129) n 24
  ascending (ix+145) n 28

@[noinline] def initializeTerms (st a f ix n : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 st 50) == 0) 6007
  SolanaM.require ((← loadU8 a 10) == 1 && (← loadU64 a 230) == 0) 6004
  params ix n
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  let now ← loadU64 clock 32
  SolanaM.require (now < 0x8000000000000000 && (← loadU64 a 181) == 0 &&
    (← loadU64 a 189) == 0 && (← loadU64 a 197) == 0) 6031
  let compressed ← loadU8 ix 8
  let next ← boundary now (if compressed == 1 then 60 else 3600)
  memcpy (f+42) (ix+8) (25+4*n)
  storeU8 a 10 2
  storeU64 a 205 next

@[noinline] def initFunding (input : Ptr) : SolanaM Unit := do
  let (g,p,d,m,st,a,f,x,sys,ix,pid) ← Input.parse9 input
  check (ix.len >= 33)
  check ((← loadU64 ix.ptr 0) == 0xe82dfe6548ec11f2 && (← loadU8 ix.ptr 8) <= 1)
  let n := (← loadU32 ix.ptr 29).toUInt64
  check (ix.len == 33+4*n)
  Govern.authority g p d pid
  market d m st pid 6007
  createFund g m f sys pid false
  createFund g m x sys pid true
  Govern.risk d m a pid
  initializeTerms (AccountView.dataPtr st) (AccountView.dataPtr a) (AccountView.dataPtr f) ix.ptr n

@[noinline] def initRisk (input : Ptr) : SolanaM Unit := do
  let (g,p,d,m,st,a,sys,ix,pid) ← Input.parse7 input
  check (ix.len == 10)
  check ((← loadU64 ix.ptr 0) == 0xec7b641c75a80439)
  Govern.authority g p d pid
  market d m st pid 6004
  risk g d m st a sys pid (← loadU16 ix.ptr 8)

@[noinline] def feedAccount (m feed : Ptr) : SolanaM Unit := do
  requireNonDup feed
  requireKeyEq (m+47) (AccountView.keyPtr feed) 6016
  let oracle := AccountView.ownerPtr feed
  -- Local oracle program ID from tests/fixtures/test-oracle.
  SolanaM.require ((← loadU64 oracle 0) == 0xf61783d6b1f85d8d &&
    (← loadU64 oracle 8) == 0x23fc04fee0556850 &&
    (← loadU64 oracle 16) == 0xd0141ee4d2fa96f1 &&
    (← loadU64 oracle 24) == 0xc13b01d511b55b3d &&
    !(← AccountView.isExecutable feed) && !(← AccountView.isWritable feed) &&
    (← AccountView.dataLen feed) == 102) 6016
  let f := AccountView.dataPtr feed
  SolanaM.require ((← loadU64 f 0) == 0x53ae1cf992c44b96) 6016
  let buf ← stackAlloc 96
  storeU32 buf 48 0x6b72616d
  seed buf 0 (buf+48) 4
  seed buf 16 (f+10) 32
  seed buf 32 (m+42) 4
  SolanaM.require ((← tryFindProgramAddress buf 3 oracle (buf+56) (buf+88)) == 0) 6016
  requireKeyEq (buf+56) (AccountView.keyPtr feed) 6016
  SolanaM.require ((← loadU8 buf 88) == (← loadU8 f 9)) 6016

-- Split before multiplying so even an arbitrary u16 cap fits at the price limit.
@[inline] def confidenceLimit (price : UInt64) (bps : UInt16) : UInt64 :=
  price / 10000 * bps.toUInt64 + (price % 10000 * bps.toUInt64) / 10000

@[noinline] def approve (m st a feed clock : Ptr) : SolanaM Unit := do
  let f := AccountView.dataPtr feed
  let price ← loadU64 f 54
  let seq ← loadU64 f 46
  SolanaM.require ((← loadU8 f 8) == 1 && seq > 0 && (← loadU32 f 42) == (← loadU32 m 42) &&
    (← loadU64 f 62) == 0 && price > 0 && price <= 1000000000000000) 6016
  let limit := confidenceLimit price (← loadU16 a 167)
  SolanaM.require ((← loadU64 f 78) == 0 && (← loadU64 f 70) <= limit) 6017
  let slot ← loadU64 clock 0
  let now ← loadU64 clock 32
  let published ← loadU64 f 86
  let time ← loadU64 f 94
  let prevTime ← loadU64 a 127
  SolanaM.require (slot >= published && slot-published <= 4000 &&
    now < 0x8000000000000000 && now >= time && now-time <= 600 &&
    published >= (← loadU64 a 119) && (prevTime >= 0x8000000000000000 || time >= prevTime)) 6018
  let prev ← loadU64 a 111
  if prev == 0 then return ()
  if ← pubkeyEq (a+79) (AccountView.keyPtr feed) then
    SolanaM.require (prev < seq) 6018
  else
    SolanaM.require ((← loadU64 a 169) < (← loadU64 st 42)) 6018

@[noinline] def emitRisk (a clock : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 184
  let e := buf+16
  seed buf 0 e 165
  storeU64 e 0 0x24fc1f6a65fc03f0
  storeU8 e 8 7
  memcpy (e+9) (a+11) 32
  memcpy (e+41) (a+75) 60
  storeU64 e 101 (← loadU64 clock 0)
  memcpy (e+109) (a+135) 32
  storeU64 e 141 (← loadU64 a 169)
  storeU64 e 149 (← loadU64 a 230)
  storeU64 e 157 (← loadU64 a 214)
  sysLogData buf 1

@[noinline] def refresh (m st a feed clock : Ptr) : SolanaM Unit := do
  feedAccount m feed
  check ((← getClock clock) == 0)
  approve m st a feed clock
  Owner.bump a 230
  let f := AccountView.dataPtr feed
  memcpy (a+79) (AccountView.keyPtr feed) 32
  storeU64 a 111 (← loadU64 f 46)
  memcpy (a+119) (f+86) 16
  memcpy (a+135) (f+54) 32
  storeU64 a 169 (← loadU64 st 42)
  storeU32 a 177 (← loadU32 m 79)
  emitRisk a clock

@[noinline] def funding (m fund pid : Ptr) : SolanaM Unit := do
  Govern.record fund pid 283 0x70b07353a75d9d9c
  requireWritable fund
  let f := AccountView.dataPtr fund
  requireKeyEq (f+10) (AccountView.keyPtr m)
  let buf ← stackAlloc 88
  storeU32 buf 48 0x646e7566
  seed buf 0 (buf+48) 4
  seed buf 16 (AccountView.dataPtr m+42) 4
  seed buf 32 (f+9) 1
  Govern.checkAddress fund pid buf 3 (buf+56)
  check ((← loadU8 f 42) <= 1 && (← loadU32 f 63) <= 32)

@[noinline] def retain (a f clock : Ptr) : SolanaM Unit := do
  let now ← loadU64 clock 32
  let deadline ← loadU64 a 205
  let count := (← loadU32 f 63).toUInt64
  check (count <= 32)
  let out := f+67+4*count
  if deadline < 0x8000000000000000 && now <= deadline then
    storeU64 out 0 (← loadU64 a 135)
    storeU64 out 8 (← loadU64 a 143)
    storeU64 out 16 (← loadU64 a 127)
    storeU64 out 24 now
    storeU64 out 32 (← loadU64 a 79)
    storeU64 out 40 (← loadU64 a 87)
    storeU64 out 48 (← loadU64 a 95)
    storeU64 out 56 (← loadU64 a 103)
    storeU64 out 64 (← loadU64 a 111)
  storeU64 out 72 now
  storeU64 out 80 (← loadU64 clock 0)

@[noinline] def inputs (d m st a pid : Ptr) (profile : UInt8) : SolanaM Unit := do
  Create.domainRecord d pid
  market d m st pid 6004
  Govern.risk d m a pid
  SolanaM.require ((← loadU8 (AccountView.dataPtr a) 10) == profile) 6004

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  if n == 9 then
    initFunding input
    return ()
  if n == 7 then
    initRisk input
    return ()
  let clock ← stackAlloc 40
  if n == 6 then
    let (d,m,st,a,f,feed,ix,pid) ← Input.parse6 input
    check (ix.len >= 8)
    check ((← loadU64 ix.ptr 0) == 0xcc93e21ed8f19916)
    inputs d m st a pid 2
    funding m f pid
    refresh (AccountView.dataPtr m) (AccountView.dataPtr st) (AccountView.dataPtr a) feed clock
    retain (AccountView.dataPtr a) (AccountView.dataPtr f) clock
    return ()
  check (n == 5)
  let (d,m,st,a,feed,ix,pid) ← Input.parse5 input
  check (ix.len >= 8)
  check ((← loadU64 ix.ptr 0) == 0x0869fde3bedaff60)
  inputs d m st a pid 1
  refresh (AccountView.dataPtr m) (AccountView.dataPtr st) (AccountView.dataPtr a) feed clock

end Program.Observe
