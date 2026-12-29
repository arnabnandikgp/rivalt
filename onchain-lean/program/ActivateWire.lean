import Activate

/-! The ten declared accounts are followed by four fee counter witnesses.
A short tuple must refuse before processing the remaining accounts. -/
namespace Program.ActivateWire
open LeanSVM

@[noinline] def declared (input pid : Ptr) : SolanaM Ptr := do
  let g := Input.firstAccount input
  let p ← AccountView.nextCursor g
  let d ← AccountView.nextCursor p
  let m ← AccountView.nextCursor d
  let st ← AccountView.nextCursor m
  let a ← AccountView.nextCursor st
  let ins ← AccountView.nextCursor a
  let fees ← AccountView.nextCursor ins
  let budget ← AccountView.nextCursor fees
  let layout ← AccountView.nextCursor budget
  let start ← AccountView.nextCursor layout
  Govern.authority g p d pid
  Observe.market d m st pid 6004
  requireWritable st
  Govern.risk d m a pid
  Activate.insurance m ins pid
  Activate.lane m fees pid false
  Activate.lane m budget pid true
  Register.layout layout pid
  requireKeyEq (AccountView.dataPtr layout+10) (AccountView.keyPtr d)
  SolanaM.require ((← loadU32 (AccountView.dataPtr layout) 42) ==
    (← loadU32 (AccountView.dataPtr m) 42)) 6021
  return start

@[inline] def remaining (q : Ptr) : SolanaM Unit := do
  let marker ← rawLoadU8 q
  SolanaM.require (marker == ABI.nonDupMarker || marker < 10) 6008

@[noinline] def short (input pid n len : Ptr) : SolanaM Unit := do
  let start ← declared input pid
  SolanaM.require (len >= 16) Err.invalidInstructionData
  if n >= 12 then
    let b ← AccountView.nextCursor start
    remaining b
    if n == 13 then
      let c ← AccountView.nextCursor b
      remaining c
  SolanaM.fail 6013

@[inline] def witness (q : Ptr) : SolanaM Unit := do
  remaining q
  requireNonDup q 6013
  SolanaM.require ((← AccountView.dataLen q) == 59) 6013

@[noinline] def four (start : Ptr) : SolanaM Unit := do
  witness start
  let b ← AccountView.nextCursor start
  witness b
  let c ← AccountView.nextCursor b
  witness c
  let d ← AccountView.nextCursor c
  witness d

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  SolanaM.require (n >= 10) Err.notEnoughAccountKeys
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  if n < 14 || len < 16 then
    short input (after+8+len) n len
  else
    if n == 14 then
      let start ← Input.skipAccounts (Input.firstAccount input) 10
      four start
    Activate.entry input

end Program.ActivateWire
