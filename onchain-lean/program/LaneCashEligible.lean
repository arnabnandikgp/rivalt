import LaneCashReleased

namespace Program.LaneCashEligible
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

open LaneCashFunded (allowed)
open LaneCashReleased (Output)
open CollectCharge (billed)

def calculate (ctx ip risk size rate n : Ptr) (neg : Bool) : SolanaM Ptr := do
  Collect.settle (ip+53) risk (ctx+160) size neg
  LaneCashRisk.splitDebt ctx (← loadU64 ip 149)
  LaneCashRisk.mark ctx ip risk size rate neg
  LaneCashRisk.funded ctx ip n

def Decision (s : SvmState) (ctx : Ptr) (op : SolanaM Ptr) (m : Funds) (x : Row) (n : Ptr)
    (yes : Prop) :=
  (yes ∧ ∃ t, Output s t ctx x m ∧ op s =
    .ok (UInt64.ofNat (post m (due x).toNat n.toNat).cash) t) ∨
  (¬ yes ∧ ∃ t, traceOf t = traceOf s ∧ op s = .err 6012 t)

theorem bounded (cap : funded m.cash m.fraction)
    (ok : allowed m n.toNat x p) : billed (due x).toNat < 2^64 := by
  have bound := ((LaneCashHealth.funded_iff _ _).mp cap).1
  have enough := ok.1
  rw [LaneCashDebt.chargeCases] at enough
  unfold limit at bound
  unfold billed CollectCeiling.charge
  unfold unit at enough
  split <;> split at enough <;> omega

theorem result (h : Source s ctx ip risk size rate neg x p m) (n : Ptr) :
    Decision s ctx (calculate ctx ip risk size rate n neg) m x n (valid x ∧ allowed m n.toNat x p) := by
  by_cases ok : valid x
  · obtain ⟨u,first,out⟩ := LaneCashSettlement.result h ok
    have read : loadU64 ip 149 u = .ok (u.readU64 (ip+149)) u := rfl
    by_cases bound : billed (due x).toNat < 2^64
    · obtain ⟨v,second,paid⟩ := LaneCashCharged.bill h ok out bound
      have inputs := LaneCashCharged.inputs h ok paid
      obtain ⟨y,third,marked⟩ := LaneCashMarkResult.run inputs
      obtain ⟨cash,held⟩ := LaneCashCharged.cash h paid
      have totals := LaneCashMarkResult.totals inputs marked cash held paid.cost paid.left
      have hi := h.layout.lower
      have cap := h.layout.pos
      have lo := h.below
      have room := h.room
      have one := paid.level
      have two := marked.level
      rcases LaneCashFunded.decision totals h.cap h.bound (by omega) (by omega) (by omega) n with
        ⟨yes,t,frame,last⟩|⟨no,t,frame,last⟩
      · refine Or.inl ⟨⟨ok,yes⟩,t,LaneCashReleased.make h paid marked frame,?_⟩
        rw [calculate,CollectSequence.bind first,CollectSequence.bind read,
          CollectSequence.bind second,CollectSequence.bind third,last]
      · refine Or.inr ⟨fun y => no y.2,t,?_,?_⟩
        · have quiet : traceOf t = traceOf y := frame.elim (fun e => congrArg traceOf e.symm)
            (fun a => a.quiet)
          exact quiet.trans (marked.quiet.trans paid.quiet)
        · rw [calculate,CollectSequence.bind first,CollectSequence.bind read,
            CollectSequence.bind second,CollectSequence.bind third,last]
    · have no := LaneCashSplit.high (fraction:=u.readU64 (ip+149))
        (LaneCashCollected.read ok out).debt bound
      refine Or.inr ⟨fun y => bound (bounded h.cap y.2),u,out.trace,?_⟩
      rw [calculate,CollectSequence.bind first,CollectSequence.bind read,
        CollectSequence.refused no]
  · obtain ⟨u,first,quiet⟩ := LaneCashSettlement.refused h ok
    exact Or.inr ⟨fun y => ok y.1,u,quiet,by rw [calculate,CollectSequence.refused first]⟩

end Program.LaneCashEligible
