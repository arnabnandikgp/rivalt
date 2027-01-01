import PlaceReplace

/-! Position lookup on the authenticated placement accounts. The vector
reader searches from its end, as the adapter retains the last matching
market. A new cross position has generation one and no prior reservation. -/
namespace Program.PlacePosition
open LeanSVM

def find (ma target n : Ptr) : SolanaM Ptr := do
  if _done : n = 0 then return 16
  else
    let i := n-1
    let id ← loadU32 (ma+154+i*96) 0
    if id.toUInt64 == target then return i
    else find ma target i
termination_by n.toNat
decreasing_by
  have nz : n.toNat ≠ 0 := fun eq => _done (UInt64.toNat_inj.mp (by rw [eq];rfl))
  change (n-1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

@[noinline] def locate (ma target : Ptr) : SolanaM Ptr := do
  let n := (← loadU32 ma 150).toUInt64
  SolanaM.require (n <= 16) 6027
  let i ← find ma target n
  SolanaM.require (i < 16 || n < 16) 6011
  return i

@[noinline] def ready (ma : Ptr) (packed : Bool) : SolanaM Unit := do
  SolanaM.require ((← loadU8 ma 78) == (if packed then 0 else 1)) 6006
  let n := (← loadU32 ma 150).toUInt64
  Owner.check (n <= 16)
  SolanaM.require ((← loadU64 (ma+154+n*96) 0) == 0) 6025

@[noinline] def cross (margin ma record market : Ptr) : SolanaM Ptr := do
  requireKeyEq (record+10) margin 6027
  SolanaM.require ((← loadU8 record 81) == 0 && (← loadU8 market 46) == 1) 6027
  let i ← locate ma (← loadU32 market 42).toUInt64
  if i == 16 then return 1
  else loadU64 (ma+154+i*96) 76

@[noinline] def isolated (margin position ip record market : Ptr) : SolanaM Ptr := do
  requireKeyEq (record+10) position 6023
  requireKeyEq (ip+10) margin 6023
  SolanaM.require ((← loadU8 ip 8) == 7 && (← loadU8 ip 44) == 0 &&
    (← loadU32 ip 53) == (← loadU32 market 42)) 6023
  SolanaM.require (((← loadU8 record 81) == 2) == ((← loadU32 ip 145) != 0)) 6023
  loadU64 ip 129

/-- Shared read-only placement checks, conditional on authentication and
admission of the risk snapshot. The caller supplies a position reader. -/
@[inline] def check (p a b x m r d slot now : Ptr) (packed : Bool) (lookup : SolanaM Ptr) :
    SolanaM Unit := do
  ready m packed
  PlaceWire.conditions p
  let gen ← lookup
  RouteCheck.verify (p+28) a b x m r d gen slot now

end Program.PlacePosition
