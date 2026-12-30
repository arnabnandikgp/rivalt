import LaneEndSerialize

namespace Program.LaneEndCommit
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame
variable {d : Loc} {x : Raw}
open LaneEndProgress
variable {b : Ptr} {budget : Raw}
open LaneEndSerialize LaneEndAdvance
open LaneEndRule (changed)
variable {prior seq : Nat} {ledger : LaneEndCredit.Ledger} {money : LaneEndMoney.Money} {k : Bool}

theorem room (ms : ma.data.length = 1698) (ps : pos.data.length = 157) (v : Nat) :
    LaneEndRule.room (initial budget (set ma 83 8 v) lane (emptyCash pos) prior seq ledger) k =
      LaneEndRule.room (initial budget ma lane pos prior seq ledger) k := by
  have a : read (set ma 83 8 v).data 99 2 = read ma.data 99 2 :=
    LaneEndField.same (by omega) (.inr (by decide))
  have c : read (set ma 83 8 v).data 101 8 = read ma.data 101 8 :=
    LaneEndField.same (by omega) (.inr (by decide))
  apply Bool.eq_iff_iff.mpr
  rw [LaneEndAdvance.host,LaneEndAdvance.host]
  simp only [allowed,LaneEndChoice.allowed,LaneEndChoice.children,LaneEndCounter.fits,
    LaneEndRevision.allowed,a,c,generation ps]

theorem advance (ms : ma.data.length = 1698) (ps : pos.data.length = 157)
    (live : byte pos 44 = 0) (principal : money.lane = 0) (fraction : money.fraction = 0)
    (h : Input s b d budget (set ma 83 8 money.root) lane (emptyCash pos))
    (prior seq : Nat) (ledger : LaneEndCredit.Ledger) (k : Bool) :
    let x := initial budget ma lane pos prior seq ledger
    let y := changed x k money
    (LaneEndRule.room x k = true ∧ ∃ post, LaneEnd.advance b d.m d.l d.p k s = .ok () post ∧
      Effect s post b d (writeBudget budget y) (writeMargin ma y) (writeLane lane y) (writePos pos y)) ∨
    (LaneEndRule.room x k ≠ true ∧ ∃ post, LaneEnd.advance b d.m d.l d.p k s = .err 6010 post ∧
      traceOf post = traceOf s ∧ OwnerReceipt.visible s (.err 6010 post) = s) := by
  have proof := LaneEndAdvance.receipt h k prior seq ledger
  dsimp only at proof ⊢
  rw [room ms ps,parentBytes (budget:=budget) (lane:=lane) (pos:=pos) prior seq ledger money k ms,
    laneBytes (budget:=budget) (ma:=ma) (pos:=pos) prior seq ledger money k h.book.size,
    posBytes (budget:=budget) (ma:=ma) (lane:=lane) prior seq ledger money k ps live principal fraction] at proof
  exact proof

end Program.LaneEndCommit
