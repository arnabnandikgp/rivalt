import CrossRequest
import Collect

/-! A packed creation consumes the address of the corresponding individual
order even when the latter has never been funded. A caller may supply it
writable. Only its owner is checked. The result is the updated used mask. -/
namespace Program.PackedWitness
open LeanSVM

@[noinline] def seek (first n key pid used : Ptr) : SolanaM Ptr := do
  let left ← Collect.seek first key n
  SolanaM.require (left != 0 && left <= n) 6025
  let i := n-left
  let acc ← Input.skipAccounts first i
  SolanaM.require (!(← pubkeyEq (AccountView.ownerPtr acc) pid)) 6025
  return used ||| (1 <<< i)

@[noinline] def creation (ma id first n key pid used : Ptr) : SolanaM Ptr := do
  let seq ← loadU64 ma 101
  SolanaM.require (seq != 0 && (id >>> 6) == seq) 6025
  seek first n key pid used

end Program.PackedWitness
