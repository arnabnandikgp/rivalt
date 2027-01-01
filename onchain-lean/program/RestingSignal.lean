import PlaceRow

/-! The same event accompanies placement, amendment, cancellation and
execution. The variable part follows the full signed candidate vector. -/
namespace Program.RestingSignal
open LeanSVM

@[noinline] def emit (row tail total : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 232
  Owner.seed p 0 (p+16) 211
  storeU64 (p+16) 0 0xdcb922011daff561
  storeU8 (p+16) 8 7
  memcpy (p+16+9) (row+10) 32
  memcpy (p+16+41) (row+50) 32
  memcpy (p+16+73) (row+42) 8
  memcpy (p+16+81) (row+148) 4
  memcpy (p+16+85) (row+82) 32
  memcpy (p+16+117) (row+152) 45
  memcpy (p+16+162) tail 16
  memcpy (p+16+178) (tail+56) 1
  memcpy (p+16+179) (tail+32) 24
  storeU64 (p+16) 203 total
  sysLogData p 1

end Program.RestingSignal
