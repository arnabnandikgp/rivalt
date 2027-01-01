import PlaceRow

namespace Program.CancelMask
open LeanSVM

/-- After selecting and validating a packed slot, mark its row inactive.
The row itself is written separately. -/
@[inline] def clear (page i : Ptr) : SolanaM Unit :=
  PlaceRow.mark page i false

end Program.CancelMask
