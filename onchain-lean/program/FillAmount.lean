import RestingTerms

namespace Program.FillAmount
open LeanSVM

/-- Price the whole allocation once, after checking its three gross
amounts. A sell limit is a floor on net proceeds. -/
@[inline] def fee (g : Ptr) := (g+4999)/5000
@[inline] def net (buy : Bool) (g : Ptr) :=
  if buy then g + fee g else g - fee g

@[inline] def price (buy : Bool) (g budget limit : Ptr) :=
  fee g <= budget && (if buy then decide (net buy g ≤ limit) else decide (limit ≤ net buy g))

/-- The third registration may be present, but only two can fill.
An unused registration contributes neither lots nor gross. -/
@[inline] def support (a b c x y z : Ptr) :=
  (a == 0 || b == 0 || c == 0) &&
  ((a == 0) == (x == 0)) && ((b == 0) == (y == 0)) && ((c == 0) == (z == 0))

@[inline] def within (q a b c : Ptr) :=
  a <= q && b <= q-a && c <= q-a-b

@[inline] def volume (q a b c : Ptr) :=
  0 < q && q <= 200000000 && within q a b c && a+b+c == q

@[inline] def gross (x y z : Ptr) := x+y+z

@[noinline] def accepts (buy : Bool) (q limit budget a b c x y z : Ptr) : Bool :=
  volume q a b c && support a b c x y z && within 1000000000000000 x y z &&
    price buy (gross x y z) budget limit

/-- The menu carries one additional gross constraint. -/
@[inline] def grossLimit (buy : Bool) (g limit : Ptr) :=
  if buy then decide (g ≤ limit) else decide (limit ≤ g)

end Program.FillAmount
