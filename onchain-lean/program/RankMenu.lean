import FillAmount

namespace Program.RankMenu
open LeanSVM

@[inline] def slot (p i : Ptr) := p+i*24

/-- The menu header has already checked a positive signed quantity
and matched the maker count. The ordinary search size cap belongs to
financial admission and is not a structural test on menu vectors. -/
@[inline] def legal (makers q a b c : Ptr) : Bool :=
  (makers >= 2 || b == 0) && (makers >= 3 || c == 0) &&
    (a == 0 || b == 0 || c == 0) && FillAmount.within q a b c && a+b+c == q

def distinct (p n a b c : Ptr) : SolanaM Unit := do
  if h : n = 0 then return ()
  else
    let r := slot p (n-1)
    let x ← loadU64 r 0
    let y ← loadU64 r 8
    let z ← loadU64 r 16
    SolanaM.require (a != x || b != y || c != z) 6025
    distinct p (n-1) a b c
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e];rfl))
  rw [UInt64.toNat_sub_of_le,show (1 : Ptr).toNat = 1 by rfl]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by change 1 ≤ n.toNat;omega)

/-- All structural refusals use the same instruction error. Validate
each triple against the preceding prefix, starting at the final row. -/
def vectors (p makers q n : Ptr) : SolanaM Unit := do
  if h : n = 0 then return ()
  else
    let r := slot p (n-1)
    let a ← loadU64 r 0
    let b ← loadU64 r 8
    let c ← loadU64 r 16
    SolanaM.require (legal makers q a b c) 6025
    distinct p (n-1) a b c
    vectors p makers q (n-1)
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e];rfl))
  rw [UInt64.toNat_sub_of_le,show (1 : Ptr).toNat = 1 by rfl]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by change 1 ≤ n.toNat;omega)

end Program.RankMenu
