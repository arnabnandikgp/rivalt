import Observe

/-! Select refresh by the signed discriminator, including when the
account count would otherwise route to a setup instruction. -/
namespace Program.ObserveWire
open LeanSVM

@[inline] def count (tag : Ptr) : Ptr :=
  if tag == 0x0869fde3bedaff60 then 5 else if tag == 0xcc93e21ed8f19916 then 6 else 0

@[noinline] def surplus (input pid n : Ptr) : SolanaM Unit := do
  let d := Input.firstAccount input
  let m ← AccountView.nextCursor d
  let st ← AccountView.nextCursor m
  let a ← AccountView.nextCursor st
  let b ← AccountView.nextCursor a
  if n == 5 then
    Observe.inputs d m st a pid 1
    requireKeyEq (AccountView.dataPtr m+47) (AccountView.keyPtr b) 6016
  else
    let feed ← AccountView.nextCursor b
    Observe.inputs d m st a pid 2
    Observe.funding m b pid
    requireKeyEq (AccountView.dataPtr m+47) (AccountView.keyPtr feed) 6016
  SolanaM.fail 6000

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let required := count (← rawLoadU64 (after+8))
  if required == 0 || n == required then
    Observe.entry input
  else
    SolanaM.require (n >= required) Err.notEnoughAccountKeys
    surplus input (after+8+len) required

end Program.ObserveWire
