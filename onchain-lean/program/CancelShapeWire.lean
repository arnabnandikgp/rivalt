import Owner

namespace Program.CancelShape
open LeanSVM

/-- Local-unified cancellation discriminators, read as little-endian words. -/
@[inline] def tag (packed : Bool) : UInt64 :=
  if packed then 0x906a8d34c256fba9 else 0xd6074ddc45868a8b

/-- Only the cancellation family is dispatched here. Anchor accepts
trailing bytes after the complete fixed-width tuple. The caller still
locates the program ID after the full signed instruction. -/
@[noinline] def decode (ix len : Ptr) : SolanaM Bool := do
  SolanaM.require (8 <= len) Err.invalidInstructionData
  let got ← loadU64 ix 0
  let packed := got == tag true
  let width : Ptr := if packed then 24 else 16
  SolanaM.require (got == tag packed && width <= len) Err.invalidInstructionData
  return packed

end Program.CancelShape
