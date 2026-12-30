import LaneCashLimit

namespace Program.LaneCashExit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideDivide (pack)
open WideMemory (value Fits Apart Stored)
open Portfolio (Row valid settled due)
open CollectContribution (gross price weight products)
open CollectScratch (Area Fields Offsets)
open FundScratch (Tail)
open LaneCashHealth (Policy)
variable {s t u v y z : SvmState} {ctx ip risk size rate q slot r : Ptr}
  {x : Row} {p : Policy} {neg : Bool}
open LaneCashValuation (Layout weighted)
open LaneCashMove (Funds post)
open LaneCashHealth (funded)
open LaneCashDebt (charge used dust)
open LaneEndCredit (unit limit)
variable {m : Funds} {n : Ptr}
open LaneCashSettlement (Source)
open LaneCashCollected (Position)

open LaneCashLimit (permits stage)
open LaneCashEligible (Decision)
open LaneCashFunded (allowed)

structure Terms (s : SvmState) (ctx ip l b risk : Ptr) (x : Row) (p : Policy) (m : Funds) : Prop where
  layout : Layout ctx ip risk
  room : 112 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ctx.toNat
  rates : CollectRow.Rates x
  prior : Portfolio.validLeg x.leg
  read : CollectLeg.leg s (ip+53) = x.leg
  index : FundSigned.signed (value s (risk+181)) = x.index
  px : (s.readU64 (risk+135)).toNat = price x
  initial : (s.readU16 (risk+177)).toNat = x.initial.toNat
  old : value s (ctx+112) = 0
  lots : (s.readU64 (l+142)).toNat = p.baseLimit
  reserved : (s.readU64 (l+150)).toNat = p.reservedBase
  stress : (s.readU16 (b+50)).toNat = p.stressBps
  cash : (s.readU64 (ip+45)).toNat = m.cash
  held : (s.readU64 (ip+137)).toNat = p.reservedCash
  fraction : (s.readU64 (ip+149)).toNat = m.fraction
  cap : funded m.cash m.fraction

def eligible (m : Funds) (x : Row) (p : Policy) (n : Ptr) : Prop :=
  permits x p n ∧ valid x ∧ allowed m n.toNat x p

variable {l b : Ptr}

theorem result (h : Terms s ctx ip l b risk x p m) (n : Ptr) :
    Decision s ctx (stage ctx ip l b risk n) m x n (eligible m x p n) := by
  let q := s.readU64 (ip+57)
  let rate := (s.readU16 (b+50)).toUInt64
  have rateAt : rate.toNat = p.stressBps := by
    unfold rate
    rw [UInt16.toNat_toUInt64,h.stress]
  obtain ⟨count,sign⟩ := LaneCashLimit.quantity h.read
  have gate := LaneCashLimit.test n _ _ _ _ h.lots h.reserved count rateAt
  unfold rate at gate
  by_cases y : permits x p n
  · have src : Source s ctx ip risk (CollectLeg.size q) rate (CollectLeg.short q) x p m :=
      ⟨h.layout,h.room,h.below,h.rates,h.prior,h.read,h.index,h.px,h.initial,h.old,
        count,sign,rateAt,y.2.2,h.cash,h.held,h.fraction,h.cap⟩
    have verdict := LaneCashEligible.result src n
    unfold Decision eligible
    simp only [LaneCashLimit.step,gate.mpr y,ite_true,and_iff_right y]
    exact verdict
  · refine Or.inr ⟨fun z => y z.1,s,rfl,?_⟩
    simp only [LaneCashLimit.step,mt gate.mp y,Bool.false_eq_true,ite_false]

theorem prepare (op : Collect.snapshot ctx (ip+53) s = .ok risk t)
    (h : Terms t ctx ip l b risk x p m) (n : Ptr) :
    (eligible m x p n ∧ ∃ u, LaneCashReleased.Output t u ctx x m ∧
      LaneCashRisk.prepare ctx ip l b n s =
        .ok (UInt64.ofNat (post m (due x).toNat n.toNat).cash) u) ∨
    (¬eligible m x p n ∧ ∃ u, traceOf u = traceOf t ∧
      LaneCashRisk.prepare ctx ip l b n s = .err 6012 u) := by
  simp only [LaneCashLimit.split,CollectSequence.bind op]
  exact result h n

theorem refused {code : Ptr} (op : Collect.snapshot ctx (ip+53) s = .err code t)
    (l b n : Ptr) : LaneCashRisk.prepare ctx ip l b n s = .err code t := by
  rw [LaneCashLimit.split,CollectSequence.refused op]

end Program.LaneCashExit
