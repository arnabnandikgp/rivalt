import FillAmount

namespace Program.RankOffer
open LeanSVM

@[inline] def bit (q : Ptr) : Ptr := if q == 0 then 0 else 1
@[inline] def size (a b c : Ptr) : Ptr := bit a + bit b + bit c

@[inline] def first (x y : Ptr) (next : Bool) : Bool := x > y || (x == y && next)

/-- Fewer makers win an all-in tie. Next prefer the lexicographically
earlier active registration IDs, then more lots at the first difference.
The IDs are in the order signed by the trader. -/
@[noinline] def better (buy : Bool) (p r a b c x y z : Ptr) : Bool :=
  let lots := first a x (first b y (c > z))
  let ids := first (bit a) (bit x) (first (bit b) (bit y) (first (bit c) (bit z) lots))
  let tie := first (size x y z) (size a b c) ids
  if buy then first r p tie else first p r tie

end Program.RankOffer
