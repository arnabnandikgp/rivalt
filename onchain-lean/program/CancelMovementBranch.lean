import CancelMovementSlot

namespace Program.CancelMovementBranch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMemberDecision (kind Built)
open PlacementMemberSource (Source)
open TickMemberRead (orders)
open Venue.Release (leg)
open PlacementSite (Data origin site shard)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {ctx a l r held dest : Ptr} {ip rec layout : Raw}
open CancelMovementSlot (count changed preserved)
open CancelMovement (prepare plan select check)

/-- On the successful decrement path the input count is positive.
Another outstanding order wins over the flat-position test. -/
def target (ip : Raw) : UInt8 :=
  if count ip = 1 then if (leg ip).q = 0 then 0 else 1 else 2

theorem active (ip : Raw) : target ip = 1 ↔ count ip = 1 ∧ (leg ip).q ≠ 0 := by
  by_cases last : count ip = 1 <;> by_cases flat : (leg ip).q = 0 <;> simp [target,last,flat]

theorem pending (ip : Raw) : target ip = 2 ↔ count ip ≠ 1 := by
  by_cases last : count ip = 1 <;> by_cases flat : (leg ip).q = 0 <;> simp [target,last,flat]

theorem idle (ip : Raw) : target ip = 0 ↔ count ip = 1 ∧ (leg ip).q = 0 := by
  by_cases last : count ip = 1 <;> by_cases flat : (leg ip).q = 0 <;> simp [target,last,flat]

variable (im : BytesAt s a ip.data) (size : ip.data.length = 157)
    (ok : CancelSlot.change (a+53) held s = .ok () t)
include im size ok

theorem mapping :
    0 < count ip ∧ kind ip = 2 ∧ kind (changed ip held) = target ip ∧
    origin (changed ip held) = origin ip := by
  have n := (CancelMovementSlot.slot im size ok).2.1
  obtain ⟨_,same,cash,fraction⟩ := preserved size held
  have before : orders ip = true := bne_iff_ne.mpr (show count ip ≠ 0 by omega)
  refine ⟨by omega,by rw [kind,TickMemberTag.tag,ite_eq_left before],?_,?_⟩
  · rw [kind,TickMemberTag.tag,same,target]
    by_cases last : count ip = 1
    · have empty : orders (changed ip held) = false := by
        apply Bool.eq_false_iff.mpr
        exact fun h => (show count (changed ip held) ≠ 0 from bne_iff_ne.mp h) (by omega)
      rw [empty,ite_eq_right (by decide),ite_eq_left last]
    · have more : orders (changed ip held) = true :=
        bne_iff_ne.mpr (show count (changed ip held) ≠ 0 by omega)
      rw [ite_eq_left more,ite_eq_right last]
  · rw [origin,origin,same,cash,fraction]

/-- The previous image was checked on load. There is no prior tick
to remove. The requirement does not depend on the order's generation. -/
theorem prior (d : Data u ctx a r l ip rec layout)
    (loaded : Tick.before ctx r a l u = .ok () v) :
    byte rec 81 = 2 ∧ Wire.read rec.data 92 16 = 0 ∧
    TickMemberFunds.allowed (word ip 45) (word ip 149) ∧
    Built u v ctx a l ip := by
  have endAt := d.record.fits
  rw [d.recSize] at endAt
  have := d.high
  have := d.limit
  obtain ⟨valid,w,_,built,step⟩ :=
    (PlacementMemberDecision.decision d.src (by omega) endAt).mp loaded
  have good := (PlacementSite.terms d).mp valid
  have old := (mapping im size ok).2.1
  rw [ite_eq_right (by rw [old];decide)] at step
  cases step
  exact ⟨good.2.1.symm.trans old,good.2.2 old,good.1.2.1,built⟩

end Program.CancelMovementBranch
