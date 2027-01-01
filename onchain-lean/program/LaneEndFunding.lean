import LaneEndCommit

namespace Program.LaneEndFunding
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame
variable {d : Loc} {x : Raw}
open LaneEndAdvance LaneEndSerialize
open LaneEndCredit
open LaneEndMoney (Money credit)
variable {b : Ptr} {budget : Raw} {before : Money} {paid : Ledger}

/-- Economic facts known after residual release, before the principal
transfer. The limit test for a zero-credit release is deferred. -/
structure Funded (ma pos : Raw) (before : Money) (paid : Ledger) : Prop where
  margin : ma.data.length = 1698
  position : pos.data.length = 157
  root : read ma.data 83 8 = before.root
  principal : read pos.data 45 8 = before.lane
  units : before.fraction = 0 ∨ (before.prior < unit ∧ before.residualSeq+1 < 2^64)
  credited : pay before.ledger (credit before) = some paid
  fits : credit before = 0 ∨ before.root+credit before ≤ limit

def credited (ma : Raw) (x : Money) := set ma 83 8 (x.root + credit x)
def drained (pos : Raw) := set pos 149 8 0

variable (h : Funded ma pos before paid)
include h

theorem amount :
    read (drained pos).data 45 8 = before.lane ∧
    read (credited ma before).data 83 8 = before.root+credit before := by
  have m := h.margin
  have p := h.position
  have fit : before.root+credit before < 256^8 := by
    rcases h.fits with z|cap
    · rw [z,Nat.add_zero,← h.root];exact OwnerDelegate.readBound _ _ _
    · unfold limit at cap;omega
  exact ⟨(LaneEndField.same (by omega) (.inl (by decide))).trans h.principal,
    LaneEndField.store (by omega) fit⟩

theorem totalCash :
    LaneEndPrincipal.root (credited ma before) (drained pos) =
      (LaneEndMoney.changed before paid).root := by
  rw [LaneEndPrincipal.root,(amount h).1,(amount h).2]
  simp only [LaneEndMoney.changed,Nat.add_right_comm]

theorem admitted :
    LaneEndPrincipal.allowed (credited ma before) (drained pos) ↔
      LaneEndMoney.release before = some (LaneEndMoney.changed before paid) := by
  rw [LaneEndPrincipal.allowed,(amount h).1,totalCash h,LaneEndMoney.decision]
  have units := h.units
  have cap := h.fits
  constructor
  · intro ok
    refine ⟨?_,paid,h.credited,rfl⟩
    simp only [LaneEndMoney.ready,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq]
    change before.lane = 0 ∨ before.root+before.lane+credit before ≤ limit at ok
    exact ⟨units,by omega⟩
  · rintro ⟨ok,_⟩
    simp only [LaneEndMoney.ready,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq] at ok
    exact ok.2.imp_left And.left

theorem denied :
    ¬LaneEndPrincipal.allowed (credited ma before) (drained pos) ↔
      LaneEndMoney.release before = none := by
  rw [admitted h]
  constructor
  · intro no
    cases e : LaneEndMoney.release before with
    | none => rfl
    | some y =>
      obtain ⟨yes,_⟩ := LaneEndMoney.decision.mp e
      exact (no (LaneEndMoney.decision.mpr ⟨yes,paid,h.credited,rfl⟩)).elim
  · intro none
    rw [none];simp

end Program.LaneEndFunding
