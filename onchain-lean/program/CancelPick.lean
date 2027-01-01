import PackedPick

namespace Program.CancelPick
open LeanSVM

/-- Row start inside the authenticated order page. The signed ID is
validated by select before the caller uses this address. -/
@[inline] def row (page id : Ptr) := page+109+(id%16)*390

/-- The result points to the 57-byte terms segment. Do not allocate or
reuse a slot on cancellation. A matching terminal record can be read
but cannot pass the later active-order check. -/
@[inline] def select (page id : Ptr) : SolanaM Ptr :=
  PackedPick.pick page (id%16) id false

end Program.CancelPick
