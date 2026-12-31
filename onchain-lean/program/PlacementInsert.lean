import PlacementGate
import PlacementPosting

/-! The cross slot vector stores 96-byte entries followed by the
active-session word. A new market enters at its sorted position. -/
namespace Program.PlacementInsert
open LeanSVM

@[inline] def ptr (ma i : Ptr) := ma+154+96*i

def shift (ma target n : Ptr) : SolanaM Ptr := do
  if h : n = 0 then return 0
  else
    let prev ← inputAddr (ptr ma (n-1)) 96
    if (← loadU32 prev 0).toUInt64 < target then return n
    let dst ← inputAddr (ptr ma n) 96
    memcpy dst prev 96
    shift ma target (n-1)
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun z => h (UInt64.toNat_inj.mp (by rw [z];rfl))
  change (n-1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

@[noinline] def insert (ma : Ptr) (target : UInt32) : SolanaM Ptr := do
  let n := (← loadU32 ma 150).toUInt64
  SolanaM.require (n < 16) 6011
  let i ← shift ma target.toUInt64 n
  let slot ← inputAddr (ptr ma i) 96
  memset slot 0 96
  storeU32 slot 0 target
  storeU64 slot 76 1
  let tail ← inputAddr (ptr ma (n+1)) 8
  storeU64 tail 0 0
  storeU32 ma 150 (n+1).toUInt32
  return i

end Program.PlacementInsert
