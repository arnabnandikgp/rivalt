import LaneCashMarkResult

namespace Program.LaneCashSettlement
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

open Portfolio (within pending coefficientLimit validLeg)

structure Source (s : SvmState) (ctx ip risk size rate : Ptr) (neg : Bool)
    (x : Row) (p : Policy) (m : Funds) : Prop where
  layout : Layout ctx ip risk
  room : 112 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ctx.toNat
  rates : CollectRow.Rates x
  prior : validLeg x.leg
  read : CollectLeg.leg s (ip+53) = x.leg
  index : FundSigned.signed (value s (risk+181)) = x.index
  px : (s.readU64 (risk+135)).toNat = price x
  initial : (s.readU16 (risk+177)).toNat = x.initial.toNat
  old : value s (ctx+112) = 0
  count : size.toNat = x.leg.q.natAbs
  sign : neg = true ↔ x.leg.q < 0
  stress : rate.toNat = p.stressBps
  bound : p.stressBps ≤ 10000
  cash : (s.readU64 (ip+45)).toNat = m.cash
  held : (s.readU64 (ip+137)).toNat = p.reservedCash
  fraction : (s.readU64 (ip+149)).toNat = m.fraction
  cap : funded m.cash m.fraction

theorem inputs (h : Source s ctx ip risk size rate neg x p m) :
    CollectPending.Inputs s (ip+53) risk (ctx+160) size neg x := by
  have room := h.room
  have below := h.below
  have a := LaneCashValuation.area h.layout
  exact ⟨⟨by omega,by have := a.row;omega,a.slotAbove,a.slotEnd⟩,
    ⟨h.prior,h.rates.2.2.2.1⟩,h.read,h.index,h.count,h.sign⟩

theorem result (h : Source s ctx ip risk size rate neg x p m) (ok : valid x) :
    ∃ u, Collect.settle (ip+53) risk (ctx+160) size neg s = .ok () u ∧
      CollectNet.Output s u (ctx+160) x := by
  have spec := CollectSettle.checked (inputs h)
  obtain ⟨u,run⟩ := spec.complete (((CollectRow.validRow h.rates).mp ok).2)
  exact ⟨u,run,(spec.committed run).2⟩

theorem refused (h : Source s ctx ip risk size rate neg x p m) (bad : ¬valid x) :
    ∃ u, Collect.settle (ip+53) risk (ctx+160) size neg s = .err 6012 u ∧
      traceOf u = traceOf s := by
  have a := inputs h
  have invalid : ¬ within (pending x) coefficientLimit = true :=
    fun accept => bad ((CollectRow.validRow h.rates).mpr ⟨h.prior,accept⟩)
  obtain ⟨t,head,e⟩ := CollectPending.checkpoint a
  let q := t.stackSp-32
  have level : q.toNat+32 = s.stackSp.toNat := by
    have room := a.space.room
    unfold q
    rw [e.level,UInt64.toNat_sub_of_le s.stackSp 32 (UInt64.le_iff_toNat_le.mpr room),
      show (32:Ptr).toNat = 32 by rfl]
    omega
  have alloc : stackAlloc 32 t = .ok q {t with stackSp := q} := rfl
  obtain ⟨u,second,f⟩ := CollectPending.funding a e level
  have check : Collect.coefficient (q+16) u = .err 6012 u := by
    rw [CollectCoefficient.check,f.eq,FundSigned.representable _ (CollectAmounts.limits a.admitted).2.1,
      SolanaM.require,ite_eq_right invalid]
    rfl
  refine ⟨u,?_,f.quiet.trans e.quiet⟩
  rw [CollectSettle.split,CollectSequence.bind head,CollectSequence.bind alloc,
    CollectSequence.bind second,CollectSettle.finish,CollectSequence.refused check]

end Program.LaneCashSettlement
