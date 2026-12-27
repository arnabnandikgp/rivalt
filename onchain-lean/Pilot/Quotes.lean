import LeanSVM.CPI
import Pilot.Select

/-! Execute the projected two-lot selector and confirm an A/B split against two
real maker programs. The harness supplies the three book snapshots and financial
inputs. There are no clearing account writes or production order signatures. -/
namespace Pilot.Quotes
open LeanSVM LeanSVM.CPI

@[noinline] def confirm (book price producer : AccountView) (leg : Ptr) : SolanaM UInt64 := do
  SolanaM.require (← AccountView.isExecutable producer) Err.incorrectProgramId
  SolanaM.require (← pubkeyEq (AccountView.ownerPtr book) (AccountView.keyPtr producer)) Err.illegalOwner
  SolanaM.require (← pubkeyEq (AccountView.ownerPtr price) (AccountView.keyPtr producer)) Err.illegalOwner
  SolanaM.require ((← loadU64 leg 0) == 0x7bd59286f76d2a95) Err.invalidInstructionData
  let buf ← stackAlloc 392
  let metas := buf + 40
  let infos := buf + 72
  let result := buf + 184
  let returnedBy := buf + 352
  let cmp := buf + 384
  writeMeta metas book 0 0
  writeMeta (metas + 16) price 0 0
  writeAccountInfo infos book
  writeAccountInfo (infos + 56) price
  writeInstruction buf (AccountView.keyPtr producer) metas 2 leg 142
  let status ← sysInvokeSignedC buf infos 2 0 0
  SolanaM.require (status == 0) status
  let count ← sysGetReturnData result 166 returnedBy
  SolanaM.require (count == 166) Err.invalidAccountData
  SolanaM.require (← pubkeyEq returnedBy (AccountView.keyPtr producer)) Err.incorrectProgramId
  -- Echo the 134-byte request, then sequence, gross, remaining and anchor.
  sysMemcmp result (leg + 8) 166 cmp
  SolanaM.require ((← loadU32 cmp 0) == 0) Err.invalidAccountData
  return ← loadU64 result 142

def entry (input : Ptr) : SolanaM Unit := do
  SolanaM.require ((← Input.numAccounts input) == 6) Err.invalidArgument
  let (b₁, p₁, a, b₂, p₂, b, ix, _) ← Input.parseStrict6 input
  SolanaM.require (ix.len == 452) Err.invalidInstructionData
  let ka := AccountView.keyPtr a
  let kb := AccountView.keyPtr b
  -- Pin both program identities in the order of the test.
  SolanaM.require ((← loadU64 ka 0) == 0x0ca896419b1190f3 && (← loadU64 ka 8) == 0x107f87bf6b88b1bf &&
    (← loadU64 ka 16) == 0x3107511c1894a784 && (← loadU64 ka 24) == 0xf96761022de3f3b3) Err.incorrectProgramId
  SolanaM.require ((← loadU64 kb 0) == 0xf529812e61496cf9 && (← loadU64 kb 8) == 0xcd28f5f77dd8275d &&
    (← loadU64 kb 16) == 0x2b10f1c9be5a65f3 && (← loadU64 kb 24) == 0x35b8cd5503320b5b) Err.incorrectProgramId
  let selected ← stackAlloc 88
  Select.plan ix.ptr selected
  -- Only the selected one-lot buy from each of maker 1 and maker 2 is in scope.
  SolanaM.require ((← loadU64 ix.ptr 8) == 1 && (← loadU64 selected 0) == 1 &&
    (← loadU64 selected 8) == 1) Err.invalidArgument
  let first := ix.ptr + 104
  let second := first + 174
  SolanaM.require ((← loadU32 first 105) == 1 && (← loadU32 second 105) == 2 &&
    (← loadU8 first 117) == 0 && (← loadU8 second 117) == 0 &&
    (← loadU64 first 118) == 1 && (← loadU64 second 118) == 1) Err.invalidArgument
  SolanaM.require (← pubkeyEq (first + 9) (second + 9)) Err.invalidArgument
  SolanaM.require (← pubkeyEq (first + 41) (second + 41)) Err.invalidArgument
  let left ← confirm b₁ p₁ a first
  let right ← confirm b₂ p₂ b second
  SolanaM.require (left == (← loadU64 ix.ptr 40) && right == (← loadU64 ix.ptr 48)) Err.invalidAccountData
  let fee ← loadU64 selected 32
  let ceiling ← loadU64 ix.ptr 80
  let limit ← loadU64 ix.ptr 72
  SolanaM.require (accepts left right fee ceiling limit) Err.invalidArgument
  let total ← stackAlloc 8
  storeU64 total 0 (left + right + fee)
  sysSetReturnData total 8

end Pilot.Quotes
