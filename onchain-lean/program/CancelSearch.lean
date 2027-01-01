import Owner

/-! Cross cancellation reads the existing slot only. The loop follows
the pinned Rust 1.97.1 slice search. Equality keeps searching right.
The two branches shrink by the same amount even for odd lengths. -/
namespace Program.CancelSearch
open LeanSVM

@[inline] def ptr (ma i : Ptr) := ma+154+i*96

def seek (ma : Ptr) (wanted : UInt32) (base size : Ptr) : SolanaM Ptr := do
  if _more : 1 < size then
    let half := size / 2
    let mid := base + half
    let found ← loadU32 (ptr ma mid) 0
    seek ma wanted (if wanted < found then base else mid) (size - half)
  else
    SolanaM.require (size != 0) 6027
    SolanaM.require ((← loadU32 (ptr ma base) 0) == wanted) 6027
    return base
termination_by size.toNat
decreasing_by
  have large : 1 < size.toNat := UInt64.lt_iff_toNat_lt.mp _more
  have half : (size/2).toNat = size.toNat/2 := UInt64.toNat_div ..
  rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega))]
  omega

/-- The caller has selected cross margin. The capacity guard excludes
unsupported images before any slot read. It is outside Rust parity. -/
@[noinline] def index (ma margin record : Ptr) (wanted : UInt32) : SolanaM Ptr := do
  let linked ← pubkeyEq (record+10) margin
  let indexed ← loadU8 record 81
  SolanaM.require (linked && indexed == 0) 6023
  let n := (← loadU32 ma 150).toUInt64
  SolanaM.require (n <= 16) 6099
  seek ma wanted 0 n

@[inline] def select (ma margin record row : Ptr) : SolanaM Ptr := do
  let wanted ← loadU32 row 148
  let i ← index ma margin record wanted
  return ptr ma i

end Program.CancelSearch
