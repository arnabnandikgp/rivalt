import CohortCloseDrawInput

namespace Program.CohortCloseDrawCharge
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseRule (header)
open CohortCloseView (width)
open CohortCloseSettlement (budget gross)
open AccountView (dataPtr)
open FlatDefaultRule (epoch period limit old source funded cap)
open LaneEndSigns (wordNat)
open SweepFeesMath (plus)
open SweepFeesEligible (load requireStep)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s t v : SvmState} {g : Ptr} {rt : StartRule.Runtime} {i : Nat}
open CohortCloseDrawInput (Input amount fits)

abbrev eligible (b : CohortCloseRule.Bundle) (k : CohortClosePlan.Quote) :=
  let f := b.cash
  k.draw ≤ funded f ∧ funded f ≤ cap ∧ funded f ≤ source f ∧
  limit f ≤ cap ∧ old f ≤ limit f ∧ period f ≤ epoch f ∧ gross b k ≤ limit f

def charge (q : CohortCloseWire.Slots) (k : CohortClosePlan.Quote) :=
  FlatDefaultPlan.budget (dataPtr q.risk) (dataPtr q.i) (dataPtr q.v) (dataPtr q.j) (amount k)

theorem grossFit (ok : eligible b k) (sz : k.draw ≤ cap) :
    FlatDefaultBudget.grossWord b.cash (amount k) = UInt64.ofNat (gross b k) := by
  have bound := Nat.le_trans ok.2.2.2.2.2.2 ok.2.2.2.1
  have h : (if word b.j.raw 116 == word b.risk.raw 197 then word b.j.raw 124 else (0:Ptr)).toNat =
      (if period b.cash = epoch b.cash then old b.cash else 0) := by
    simp only [beq_iff_eq,← UInt64.toNat_inj,wordNat,period,epoch,old,CohortCloseRule.Bundle.cash]
    split <;> simp_all only [wordNat,ite_true,ite_false,UInt64.toNat_zero]
  apply FlatDefaultReserve.asWord
  change ((if word b.j.raw 116 == word b.risk.raw 197 then word b.j.raw 124 else (0:Ptr)) +
    amount k).toNat = _
  rw [plus (by rw [h,fits sz];exact Nat.lt_of_le_of_lt bound (by decide)),h,fits sz]
  rfl

theorem charged (im : Input s q b) (hd : header rt b) (sz : k.draw ≤ cap) :
    charge q k s = .ok g t ↔ eligible b k ∧ g = UInt64.ofNat (gross b k) ∧ t = s := by
  have wi : 92 ≤ b.i.raw.data.length := (width hd).i
  have wj : 204 ≤ b.j.raw.data.length := (width hd).j
  have wv : 165 ≤ b.v.raw.data.length := (width hd).v
  have wr : 243 ≤ b.risk.raw.data.length := (width hd).risk
  have a76 : s.readU64 (dataPtr q.i+76) = word b.i.raw 76 :=
    OwnerRead.wordAt im.i.image 76 (by omega)
  have a108 : s.readU64 (dataPtr q.j+108) = word b.j.raw 108 :=
    OwnerRead.wordAt im.j.image 108 (by omega)
  have a124 : s.readU64 (dataPtr q.j+124) = word b.j.raw 124 :=
    OwnerRead.wordAt im.j.image 124 (by omega)
  have a116 : s.readU64 (dataPtr q.j+116) = word b.j.raw 116 :=
    OwnerRead.wordAt im.j.image 116 (by omega)
  have a197 : s.readU64 (dataPtr q.risk+197) = word b.risk.raw 197 :=
    OwnerRead.wordAt im.risk.image 197 (by omega)
  have a64 : s.readU64 (dataPtr q.v+64) = word b.v.raw 64 :=
    OwnerRead.wordAt im.v.bytes 64 (by omega)
  have mid : charge q k s = .ok g t ↔
      eligible b k ∧ g = FlatDefaultBudget.grossWord b.cash (amount k) ∧ t = s := by
    simp only [charge,FlatDefaultPlan.budget,load,requireStep,a76,a108,a124,a116,a197,a64,
      FlatDefaultLimits.eligible,fits sz,wordNat,eligible,gross,FlatDefaultBudget.grossWord,
      funded,source,limit,old,period,epoch,CohortCloseRule.Bundle.cash,Pure.pure,SolanaM.pure,
      SvmStep.ok.injEq]
    exact and_congr_right fun _ => and_congr eq_comm eq_comm
  rw [mid]
  exact and_congr_right fun ok => by rw [grossFit ok sz]

end Program.CohortCloseDrawCharge
