import GovernRole

/-! The local unified router supplies one of four selectors. Check the
signed account count and Borsh prefix before entering the mutation body.
The original invocation, including any suffix, is passed through intact. -/
namespace Program.GovernWire
open LeanSVM

@[inline] def count (tag : UInt64) : UInt64 :=
  if tag == 0x974bd1a862a2df24 then 4
  else if tag == 0x9fc6950b7b1ffb52 then 6
  else 5

@[inline] def width (tag : UInt64) : UInt64 :=
  if tag == 0x974bd1a862a2df24 then 16
  else if tag == 0x9fc6950b7b1ffb52 then 18
  else if tag == 0xb69b8dc86b53af65 then 17
  else 52

/-- A short tuple or surplus account still runs the declared account
constraints. No business operation is attempted on this path. -/
@[noinline] def validate (input pid needed : Ptr) : SolanaM Unit := do
  let g := Input.firstAccount input
  let p ← AccountView.nextCursor g
  let d ← AccountView.nextCursor p
  let a ← AccountView.nextCursor d
  Govern.authority g p d pid
  if needed == 4 then
    GovernRole.context d a pid
    return ()
  let st ← AccountView.nextCursor a
  Govern.marketState d a st pid (if needed == 6 then 6007 else 6004)
  if needed == 6 then
    Govern.live (AccountView.dataPtr st)
    let risk ← AccountView.nextCursor st
    Govern.risk d a risk pid

def reject (input pid needed code : Ptr) : SolanaM Unit := do
  validate input pid needed
  SolanaM.fail code

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← loadU64 (after+8) 0
  let needed := count tag
  SolanaM.require (n >= needed) Err.notEnoughAccountKeys
  if len >= width tag && n == needed then
    Govern.entry input
    return ()
  let code := if len >= width tag then 6000 else Err.invalidInstructionData
  reject input (after+8+len) needed code

end Program.GovernWire
