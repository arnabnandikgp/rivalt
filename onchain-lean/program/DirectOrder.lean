import RankHeader
import FillCheck

namespace Program.DirectOrder
open LeanSVM

@[inline] def best : Ptr := 0xc224207d7fa51823
@[inline] def menu : Ptr := 0x303f8c998a66ae77
@[inline] def route : Ptr := 0x1756ed8c79510ef6
@[inline] def unwind : Ptr := 0xfbd63256b6b3f9bf

@[inline] def explicit (tag : Ptr) := tag == route || tag == unwind
@[inline] def known (tag : Ptr) := tag == best || tag == menu || explicit tag
@[inline] def offset (n : Ptr) := 116+n*44

/-- The signed discriminator fixes the order policy. At this point the
signer's account has been selected by the caller. Height is a runtime input. -/
@[noinline] def dispatch (p len height : Ptr) : SolanaM Ptr := do
  SolanaM.require (8 <= len) Err.invalidInstructionData
  let tag ← loadU64 p 0
  SolanaM.require (known tag) Err.invalidInstructionData
  SolanaM.require (height == 1) 6025
  return tag

@[noinline] def inspect (p len n : Ptr) : SolanaM Unit := do
  let q ← loadU64 p 40
  let i := offset n
  let k ← RankHeader.decode (p+i) (len-i)
  RankHeader.validate (p+i) n q k

@[noinline] def signature (p len height : Ptr) : SolanaM Ptr := do
  let tag ← dispatch p len height
  let n ← FillIntent.span (p+8) (len-8)
  if tag == menu then inspect (p+8) (len-8) n
  return tag

@[inline] def short (q : Ptr) := decide (0x8000000000000000 ≤ q)
@[inline] def magnitude (q : Ptr) := if short q then 0-q else q
@[inline] def trim (q : Ptr) (buy : Bool) (qty : Ptr) :=
  q != 0 && buy == short q && qty <= magnitude q

/-- Session follows the serialized vector, including for a margin with
zero slots. The caller proves the margin and position have been loaded. -/
@[noinline] def trade (p m tag q : Ptr) (restricted : Bool) : SolanaM Unit := do
  let kind ← loadU8 m 79
  SolanaM.require (kind == (if tag == unwind then 1 else 0)) 6005
  let n := (← loadU32 m 150).toUInt64
  SolanaM.require (n <= 16) Err.invalidInstructionData
  let active ← loadU64 (m+154+n*96) 0
  if tag == unwind || restricted || active != 0 then
    let side ← loadU8 p 39
    let qty ← loadU64 p 40
    SolanaM.require (trim q (side == 1) qty) 6020

end Program.DirectOrder
