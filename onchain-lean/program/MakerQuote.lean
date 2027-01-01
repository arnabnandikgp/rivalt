import MakerQuoteMath
import MakerPublish

namespace Program.MakerQuote
open LeanSVM Owner

@[noinline] def capacity (shape p side inventory consumed : Ptr) : SolanaM Ptr := do
  let mode ← loadU8 shape 0
  SolanaM.require (mode != 0 && side <= 1 && inventory+100000000 <= 200000000 &&
    consumed <= 100000000) 6004
  let count ← if side == 0 then loadU8 shape 44 else loadU8 shape 43
  SolanaM.require (0 < count && count <= 8) 6004
  let depth ← loadU64 (p+(count.toUInt64-1)*24) 0
  SolanaM.require (consumed < depth) 6004
  let room := depth-consumed
  let cap ← if side == 0 then loadU64 shape 35 else loadU64 shape 27
  let limit := if mode == 3 then 0 else cap
  let headroom := if side == 0 then limit+inventory else limit-inventory
  SolanaM.require (0 < headroom && headroom <= 200000000) 6004
  return if room < headroom then room else headroom

@[noinline] def respond (ix sequence amount remaining anchor : Ptr) : SolanaM Unit := do
  let result ← stackAlloc 168
  memcpy result (ix+8) 134
  storeU64 result 134 sequence
  storeU64 result 142 amount
  storeU64 result 150 remaining
  storeU64 result 158 anchor
  setReturnData result 166

@[noinline] def calculate (shape a ix : Ptr) : SolanaM Unit := do
  MakerCurve.validate shape
  let side := (← loadU8 ix 117).toUInt64
  let lots ← loadU64 ix 118
  let inventory ← loadU64 ix 126
  let consumed ← loadU64 ix 134
  let anchor ← loadU64 a 58
  SolanaM.require (0 < anchor && anchor <= 1000000) 6004
  let p := if side == 0 then shape+237 else shape+45
  let available ← capacity shape p side inventory consumed
  SolanaM.require (0 < lots && lots <= available) 6004
  let target ← loadU64 shape 3
  let x := if side == 0 then 200000000+target-inventory else 200000000+inventory-target
  let amount ← MakerQuoteMath.gross p consumed lots x shape side anchor
  respond ix (← loadU64 a 50) amount (available-lots) anchor

@[noinline] def read (b a ix : Ptr) : SolanaM Unit := do
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  SolanaM.require ((← loadU8 ix 8) == 1) 6001
  requireKeyEq (ix+9) (b+42) 6001
  requireKeyEq (ix+41) (b+74) 6001
  requireKeyEq (ix+73) (b+106) 6001
  SolanaM.require ((← loadU32 ix 105) == (← loadU32 b 138)) 6001
  let epoch ← loadU64 b 182
  SolanaM.require ((← loadU64 a 50) != 0 && (← loadU64 ix 109) == epoch &&
    (← loadU64 a 42) == epoch) 6003
  let slot ← loadU64 clock 0
  let atSlot ← loadU64 a 66
  let time ← loadU64 clock 32
  let atTime ← loadU64 a 74
  SolanaM.require (slot >= atSlot && slot-atSlot <= (← loadU16 b 191).toUInt64 &&
    (time ^^^ 0x8000000000000000) >= (atTime ^^^ 0x8000000000000000) &&
    time-atTime <= 120) 6003
  calculate (b+190) a ix

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 2) Err.notEnoughAccountKeys
  let (b,a,ix,pid) ← Input.parse2 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x7bd59286f76d2a95)
  MakerPublish.book b pid
  MakerPublish.price a b pid
  SolanaM.require (ix.len >= 142) Err.invalidInstructionData
  SolanaM.require (count == 2) 6000
  read (AccountView.dataPtr b) (AccountView.dataPtr a) ix.ptr

end Program.MakerQuote
