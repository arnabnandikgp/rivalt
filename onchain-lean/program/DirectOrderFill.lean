import DirectOrder

namespace Program.DirectOrderFill
open LeanSVM

/-- The winning index is internal. A serialized AllocationMenu follows
the candidate rows. Verify both the selected row and its gross bound. -/
@[noinline] def row (table n i a b c : Ptr) : SolanaM Unit := do
  let rows := (← loadU32 (table+n*8) 12).toUInt64
  SolanaM.require (i < rows) 6026
  let r := RankMenu.slot (table+RankHeader.offset n) i
  let u ← loadU64 r 0
  let v ← loadU64 r 8
  let w ← loadU64 r 16
  SolanaM.require (a == u && b == v && c == w) 6026

@[noinline] def cap (p table x y z : Ptr) : SolanaM Unit := do
  let buy ← loadU8 p 39
  let limit ← loadU64 table 0
  SolanaM.require (FillAmount.grossLimit (buy == 1) (FillAmount.gross x y z) limit) 6026

@[inline] def selected (p i a b c x y z : Ptr) : SolanaM Unit := do
  let n := (← loadU32 p 112).toUInt64
  let table := p + DirectOrder.offset n
  row table n i a b c
  cap p table x y z

/-- Read-only postselection guard. The caller supplies authenticated
accounts, a live position, and the allocation returned by selection. -/
@[inline] def confirm (p len height sa mb actor m r d gen slot now q : Ptr)
    (restricted : Bool) (i a b c x y z : Ptr) : SolanaM Unit := do
  let tag ← DirectOrder.signature p len height
  DirectOrder.trade (p+8) m tag q restricted
  FillCheck.test (p+8) (len-8) sa mb actor m r d gen slot now (DirectOrder.explicit tag) a b c x y z
  if tag == DirectOrder.menu then selected (p+8) i a b c x y z

end Program.DirectOrderFill
