import LaneCashClear
import LaneEndAuthority

namespace Program.LaneCashLocalChecks
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
variable {s t : SvmState} {p m l : Ptr} {i : Nat} {x cap : Raw}

def margin (m : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 m 78) == 0 && (← loadU16 m 80) == 0) 6014
  LaneCashGuard.checkRoot m

def active (l : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 l 190) == 1) 6014

def shard (p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU16 p 42) == 0) 6014

def Empty (x : Raw) := byte x 78 = 0 ∧ read x.data 80 2 = 0 ∧ Venue.Owner.clear x = true

theorem zero (im : BytesAt s m x.data) (i : Nat) (fit : i+2 ≤ x.data.length) :
    s.readU16 (m+UInt64.ofNat i) = 0 ↔ read x.data i 2 = 0 := by
  rw [← UInt16.toNat_inj,OwnerRead.read16 im i fit]
  rfl

theorem root (im : BytesAt s m x.data) (size : x.data.length = 1698)
    (cap : read x.data 150 4 ≤ 16) (t : SvmState) :
    margin m s = .ok () t ↔ Empty x ∧ t = s := by
  have first : s.mem (m+78) = byte x 78 := AccountImage.asByte im 78 (by omega)
  have second : s.readU16 (m+80) = 0 ↔ read x.data 80 2 = 0 := zero im 80 (by omega)
  have clear := LaneCashClear.clear (OwnerRead.margin im size cap)
  simp [margin,bind_ok_iff,require_ok_iff,Empty,first,and_assoc]
  grind

theorem live (im : BytesAt s l x.data) (size : x.data.length = 191) (t : SvmState) :
    active l s = .ok () t ↔ byte x 190 = 1 ∧ t = s := by
  have eq : s.mem (l+190) = byte x 190 := AccountImage.asByte im 190 (by omega)
  simp [active,bind_ok_iff,require_ok_iff,eq]
  exact fun _ => eq_comm

theorem localOnly (im : BytesAt s p x.data) (size : x.data.length = 157) (t : SvmState) :
    shard p s = .ok () t ↔ read x.data 42 2 = 0 ∧ t = s := by
  have hz : s.readU16 (p+42) = 0 ↔ read x.data 42 2 = 0 := zero im 42 (by omega)
  simp [shard,bind_ok_iff,require_ok_iff]
  grind

end Program.LaneCashLocalChecks
