import OwnerPair

/-! The local Rust handler reads a selector and a fixed argument prefix.
Only the length passed to the two-account operation is normalized.
The full signed length still locates the actual receiver program ID. -/
namespace Program.OwnerWire
open LeanSVM

/- Mirror the local OwnerMargin account constraints before decoding a grant.
A well-formed margin's owner is also the first variable PDA seed. -/
@[inline] def header (owner ma pid : Ptr) : SolanaM Unit := do
  requireNonDup ma 2040
  requireWritable ma 2000
  requireKeyEq (AccountView.ownerPtr ma) pid Err.illegalOwner
  Owner.check ((← AccountView.dataLen ma) == 1698)
  let m := AccountView.dataPtr ma
  Owner.check ((← loadU64 m 0) == 0x30a1c450c38e1198)
  requireKeyEq (m+42) (AccountView.keyPtr owner) Err.invalidSeeds

@[noinline] def authorize (owner ma pid : Ptr) : SolanaM Unit := do
  header owner ma pid
  OwnerEntry.marginAddress owner ma pid
  OwnerEntry.marginLive (AccountView.dataPtr ma) 6005

def pair (owner ma : AccountView) (pid msg width : Ptr) : SolanaM Unit := do
  requireNonDup owner
  requireSigner owner
  authorize owner ma pid
  SolanaM.require (width != 0) Err.invalidInstructionData
  OwnerPair.select (AccountView.dataPtr ma) msg width

def extra (owner ma : AccountView) (pid : Ptr) (full : Bool) : SolanaM Unit := do
  requireNonDup owner
  requireSigner owner
  authorize owner ma pid
  SolanaM.require full Err.invalidInstructionData
  SolanaM.fail 6000

def many (input n : Ptr) : SolanaM Unit := do
  let owner := Input.firstAccount input
  let after ← Input.skipAccounts owner n
  let len ← rawLoadU64 after
  if len >= 8 then
    let tag ← loadU64 (after+8) 0
    if tag == 0x65c98451b3bd65eb || tag == 0xb580eb6c4c2e1ef2 then
      let ma ← AccountView.nextCursor owner
      extra owner ma (after+8+len) (tag == 0x65c98451b3bd65eb || len >= 49)
      return ()
  Owner.entry input

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  SolanaM.require (n >= 2) Err.notEnoughAccountKeys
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
      if tag == 0xb580eb6c4c2e1ef2 then
        pair owner ma pid ix.ptr (if ix.len >= 49 then 49 else 0)
        return ()
    pair owner ma pid ix.ptr ix.len
    return ()
  Owner.entry input

end Program.OwnerWire
