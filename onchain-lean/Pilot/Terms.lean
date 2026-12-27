namespace Pilot

/-- Two basis points, rounded up. Bounded by the pilot's price and lot limits. -/
@[inline] def routeFee (gross : UInt64) : UInt64 := (gross + 4999) / 5000

@[inline] def fits (total a b c : UInt64) : Bool :=
  a <= total && b <= total - a && c <= total - a - b

/-- The pilot has already collected all flat debts. Reserve the remaining holds
before allowing a withdrawal. Subtractions are guarded because these are words. -/
@[inline] def permits (cash held dues amount : UInt64) : Bool :=
  0 < amount && fits cash dues held amount

/-- One 16-bit domain, a six-decimal classic token, clearing shard zero. -/
abbrev cap : UInt64 := 1000000000000000

/-- An all-in buy limit for two separately confirmed maker gross amounts. -/
@[inline] def accepts (left right fee maxFee limit : UInt64) : Bool :=
  fee <= maxFee && fits limit left right fee

end Pilot
