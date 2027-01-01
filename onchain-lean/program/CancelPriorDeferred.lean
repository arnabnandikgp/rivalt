import CancelPriorInput

namespace Program.CancelPriorDeferred
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame below)
open CollectSequence (bind refused)
open PlacementTickEntry (Aligned header)
open Venue.Release (leg)
open TickMemberFunds (allowed)
open CancelIsolatedPath (prior)
open LaneCashLeg (spent)
variable {s t u v w z : SvmState} {ctx r a l : Ptr} {ip rec layout : Raw}
    {n m : Nat}
open CancelPriorGate (check Valid)
open CancelPriorInput (checked data)
open PlacementMemberDecision (kind Built)
open CancelMovementSlot (count)
open PlacementSite (Data Admitted)
open PlacementMemberKeep (Local)
open TickMemberRead (orders)
open CollectView (View)
variable {extra : List Raw} {known : List Key}

/-- The previous tick contribution of a position with outstanding
orders is empty, even for a flat position. -/
def Deferred (rec : Raw) := byte rec 81 = 2 ∧ Wire.read rec.data 92 16 = 0

theorem kindOf (pending : 0 < count ip) : kind ip = 2 := by
  have yes : orders ip = true := bne_iff_ne.mpr (show count ip ≠ 0 by omega)
  rw [kind,TickMemberTag.tag,ite_eq_left yes]

theorem priorIff (pending : 0 < count ip) :
    Admitted ip rec layout ↔
      allowed (word ip 45) (word ip 149) ∧ Deferred rec := by
  change (CancelMovementMember.admitted ip layout ∧ kind ip = byte rec 81 ∧
    (kind ip = 2 → Wire.read rec.data 92 16 = 0)) ↔ _
  rw [CancelMovementResult.eligible,kindOf pending]
  simp only [Deferred,show (2:UInt8) ≠ 1 by decide, false_implies,and_true,
    true_implies,eq_comm (a:=(2:UInt8))]

variable (d : Data s ctx a r l ip rec layout) (pending : 0 < count ip)
include d pending

theorem linked : Tick.before ctx r a l s = .ok () u ↔
    Admitted ip rec layout ∧ LaneCashPriorImage.make ctx a l s s = .ok () u ∧
    Built s u ctx a l ip := by
  have endAt := d.record.fits
  rw [d.recSize] at endAt
  have := d.high
  have := d.limit
  rw [PlacementMemberDecision.decision d.src (by omega) endAt,PlacementSite.terms d]
  simp only [ite_eq_right (show kind ip ≠ 1 by rw [kindOf pending];decide)]
  constructor
  · rintro ⟨good,t,op,built,last⟩
    cases last
    exact ⟨good,op,built⟩
  · rintro ⟨good,op,built⟩
    exact ⟨good,u,op,built,rfl⟩

theorem tick : (∃ u, Tick.before ctx r a l s = .ok () u) ↔
    allowed (word ip 45) (word ip 149) ∧ Deferred rec := by
  rw [← priorIff (layout:=layout) pending]
  constructor
  · rintro ⟨u,op⟩
    exact ((linked d pending).mp op).1
  · intro good
    have valid := (PlacementSite.terms d).mpr good
    have gate := PlacementMemberWidth.decision (cash:=s.readU64 (a+45))
      (scale:=s.readU64 (l+46)) d.src
    obtain ⟨u,op⟩ := gate.1.mpr valid.1
    exact ⟨u,(linked d pending).mpr ⟨good,op,gate.2 u op⟩⟩

theorem localWrite (op : Tick.before ctx r a l s = .ok () u) :
    Local s u ctx 0 ∧ u.readU8 (ctx+240) = 2 := by
  have built := ((linked d pending).mp op).2.2
  have frame := PlacementBefore.frame built d.limit
  rw [PlacementBefore.cost,kindOf pending,ite_eq_right (by decide)] at frame
  exact ⟨frame,(TickMemberTag.classification built).1.trans (kindOf pending)⟩

end Program.CancelPriorDeferred
