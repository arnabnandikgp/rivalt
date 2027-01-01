import LeanSVM.Input

/-! Dedicated local-unified selector. The private recovery transition is
absent from this profile, even if every private precondition holds.
Preserve the supported public envelope errors before the profile gate.
There is no observation of a risk balance, CPI, event or write. -/
namespace Program.ResumeIsolated
open LeanSVM

@[inline] def context (g : Ptr) : SolanaM Unit := do
  requireSigner g
  let protocol ← AccountView.nextCursor g
  let domain ← AccountView.nextCursor protocol
  let market ← AccountView.nextCursor domain
  let state ← AccountView.nextCursor market
  let risk ← AccountView.nextCursor state
  requireNonDup risk 2040
  requireWritable risk 2000
  SolanaM.fail 6000

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let g := Input.firstAccount input
  let after ← Input.skipAccounts g n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 40) Err.invalidInstructionData
  let tag ← rawLoadU64 (after + 8)
  SolanaM.require (tag == 0x2eec37bfb763f4fb) Err.invalidInstructionData
  SolanaM.require (n >= 16) Err.notEnoughAccountKeys
  context g

end Program.ResumeIsolated
