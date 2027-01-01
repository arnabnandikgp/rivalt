import CrossDeficitAccounts
import CrossDeficitHold

/-! Record a deterioration in an existing schema-7 cross liquidation session.
Only the market hold counts, their epochs and revisions, and the session
and margin counters can change. There is no cash collection or transfer. -/
namespace Program.CrossDeficit
open LeanSVM Owner
open AccountView (dataPtr dataLen nextCursor)

@[noinline] def totals (ctx : Ptr) : SolanaM Unit := do
  -- CancelKeeperTotals stores maintenance in price quanta, equity in ticks.
  Wide.times (ctx+112) (ctx+208) 10000
  Wide.times (ctx+128) (ctx+160) 1000000
  Wide.sub (ctx+112) (ctx+112) (ctx+128)
  Wide.times (ctx+128) (ctx+96) 10000
  Wide.sub (ctx+128) (ctx+112) (ctx+128)

@[noinline] def signal (s ma normal conservative : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 120
  let a := buf+16
  seed buf 0 a 98
  storeU64 a 0 0x8e1fc72560a109d3
  storeU8 a 8 7
  memcpy (a+9) (s+42) 40
  memcpy (a+49) (s+90) 8
  memcpy (a+57) (ma+101) 8
  storeU8 a 65 0
  memcpy (a+66) normal 16
  memcpy (a+82) conservative 16
  sysLogData buf 1

@[noinline] def advance (s ma : Ptr) : SolanaM Unit := do
  let step ← loadU64 s 90
  let seq ← loadU64 ma 101
  SolanaM.require (step != 0xffffffffffffffff && seq != 0xffffffffffffffff) 6010
  storeU64 s 90 (step+1)
  storeU64 ma 101 (seq+1)

@[noinline] def record (ctx ma session count : Ptr) : SolanaM Unit := do
  let s := dataPtr session
  SolanaM.require (← Wide.sign (ctx+208)) 6033
  let prior := (← loadU32 s 99).toUInt64
  SolanaM.require (prior <= 16) 6042
  storeU64 ctx 144 prior
  Wide.set (ctx+96) 0 0
  CrossDeficitHold.group ctx ma session count 0
  CrossDeficitHold.group ctx ma session count 4
  CrossDeficitHold.group ctx ma session count 8
  CrossDeficitHold.group ctx ma session count 12
  let n ← loadU64 ctx 144
  SolanaM.require (n > prior) 6033
  Collect.finish ctx
  advance s ma
  totals ctx
  signal s ma (ctx+112) (ctx+128)
  check (n <= 16 && 103+4*n <= (← dataLen session))

@[noinline] def parse (input pid n ix : Ptr) : SolanaM Unit := do
  let d := Input.firstAccount input
  let ma ← nextCursor d
  let s ← nextCursor ma
  let first ← nextCursor s
  CrossDeficitAccounts.validate d ma s pid first n ix
  let ctx ← stackAlloc 256
  let count := (← loadU32 (dataPtr ma) 150).toUInt64
  CrossDeficitPortfolio.read ctx d pid first n (dataPtr ma) count
  record ctx (dataPtr ma) s count

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← rawLoadU64 (after+8)
  SolanaM.require (tag == 0x2c6dd5ee3180b0bb) Err.invalidInstructionData
  SolanaM.require (count >= 3) Err.notEnoughAccountKeys
  SolanaM.require (len >= 24) Err.invalidInstructionData
  parse input (after+8+len) (count-3) (after+8)

end Program.CrossDeficit
