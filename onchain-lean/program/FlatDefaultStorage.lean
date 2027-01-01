import FlatDefaultLimits
import SweepFeesEligible

namespace Program.FlatDefaultStorage
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule (cap scale)
open WideValue (join)
open FlatDefaultPlan (limited whole fraction)
open SweepFeesEligible (load requireStep)
variable {s t : SvmState} {p j w n : Ptr}

def enough (x y r u : Ptr) :=
  limited x y && r < FlatDefaultPlan.scale && u == 0

def covers (x y r c n : Ptr) :=
  let used := whole x y + (fraction x y + r + (FlatDefaultPlan.scale-1))/FlatDefaultPlan.scale
  used <= c && used+n <= Cash.cap && n <= 0xffffffffffffffff-c

theorem evaluation :
    FlatDefaultPlan.capacity p j w n s = .ok () t ↔
    (enough (s.readU64 (p+48)) (s.readU64 (p+56)) (s.readU64 (j+132)) (s.readU64 (j+140)) = true ∧
    covers (s.readU64 (p+48)) (s.readU64 (p+56)) (s.readU64 (j+132)) (s.readU64 (w+64)) n = true) ∧
    t = s := by
  rw [FlatDefaultPlan.capacity,load,load,load,load,requireStep,load,require_ok_iff,and_assoc]
  rfl

theorem checked (bound : n.toNat ≤ cap) :
    FlatDefaultPlan.capacity p j w n s = .ok () t ↔
    (join (s.readU64 (j+132)) (s.readU64 (j+140)) < scale ∧
      join (s.readU64 (p+48)) (s.readU64 (p+56)) + join (s.readU64 (j+132)) (s.readU64 (j+140)) ≤
        (s.readU64 (w+64)).toNat * scale ∧
      join (s.readU64 (p+48)) (s.readU64 (p+56)) + join (s.readU64 (j+132)) (s.readU64 (j+140)) +
        n.toNat * scale ≤ cap * scale ∧
      (s.readU64 (w+64)).toNat + n.toNat < 2^64) ∧ t = s := by
  rw [evaluation]
  exact and_congr_left fun _ => FlatDefaultLimits.full _ _ _ _ _ _ bound

end Program.FlatDefaultStorage
