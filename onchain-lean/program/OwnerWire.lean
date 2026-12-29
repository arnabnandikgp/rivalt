import OwnerPair

/-! The local Rust handler reads a selector and a fixed argument prefix.
Only the length passed to the two-account operation is normalized.
The full signed length still locates the actual receiver program ID. -/
namespace Program.OwnerWire
open LeanSVM

def pair (owner ma : AccountView) (pid msg width : Ptr) : SolanaM Unit := do
  requireNonDup owner
  requireSigner owner
  Owner.requireMargin owner ma pid 6005
  OwnerPair.select (AccountView.dataPtr ma) msg width

def extra (owner ma : AccountView) (pid : Ptr) : SolanaM Unit := do
  requireNonDup owner
  requireSigner owner
  Owner.requireMargin owner ma pid 6005
  SolanaM.fail 6000

def many (input n : Ptr) : SolanaM Unit := do
  let owner := Input.firstAccount input
  let after ← Input.skipAccounts owner n
  let len ← rawLoadU64 after
  if len >= 8 then
    let tag ← loadU64 (after+8) 0
    if tag == 0x65c98451b3bd65eb || (tag == 0xb580eb6c4c2e1ef2 && len >= 49) then
      let ma ← AccountView.nextCursor owner
      extra owner ma (after+8+len)
      return ()
  Owner.entry input

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  if n > 2 then
    many input n
    return ()
  if n == 2 then
    let (owner,ma,ix,pid) ← Input.parse2 input
    if ix.len >= 8 then
      let tag ← loadU64 ix.ptr 0
      if tag == 0x65c98451b3bd65eb then
        pair owner ma pid ix.ptr 8
        return ()
      if tag == 0xb580eb6c4c2e1ef2 && ix.len >= 49 then
        pair owner ma pid ix.ptr 49
        return ()
  Owner.entry input

end Program.OwnerWire
