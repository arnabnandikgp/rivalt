import PlacementExecution

namespace Program.PlacementCloseRun
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementExecution (amount crossing minimum)
open WideMemory (value Fits Apart Stored Outside)
open WideDivide (pack)
open Portfolio (validLeg quantum)
open CollectSequence (bind)
open Rivalt.Risk (Leg)
variable {s t : SvmState} {p work b n q m : Ptr} {l : Leg} {short buy : Bool} {qty : Int}

structure Result (s t : SvmState) (p work : Ptr) (v : Int) : Prop where
  eq : value t p = pack v
  keep : ∀ j : Ptr, Outside p j → Outside work j → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem basisBound (ok : validLeg l = true) : l.basis.natAbs ≤ 10^29 := by
  obtain ⟨size,_,_,align⟩ := (CollectLeg.valid _).mp ok
  split at align
  · rw [align.1];decide
  · have := align.2.2.1
    omega

theorem run (dst : Fits p) (tmp : Fits work) (sep : Apart p work)
    (basis : FundSigned.signed (value s b) = l.basis) (ok : validLeg l = true)
    (size : n.toNat = l.q.natAbs) (sign : short = true ↔ l.q < 0)
    (lots : q.toNat = qty.natAbs) (nonzero : qty ≠ 0) (side : buy = true ↔ 0 < qty)
    (m : Ptr) :
    ∃ t, PlacementClose.realized p work b n q m short buy s = .ok () t ∧
      Result s t p work (PlacementPreview.realized l qty ((m.toNat : Int)*quantum)) := by
  have decision := crossing size sign nonzero side
  by_cases opposite : l.q * qty < 0
  · let k := if q < n then q else n
    have closed : k.toNat = min qty.natAbs l.q.natAbs := minimum size lots
    have old := ((CollectLeg.valid _).mp ok).1
    have live : l.q ≠ 0 := by intro eq;rw [eq,Int.zero_mul] at opposite;omega
    obtain ⟨u,a,cost⟩ := PlacementPortion.run (closed := k) (old := n) tmp basis
      (basisBound ok) (by omega) (by omega) (by omega) short
    obtain ⟨v,e,gross⟩ := amount u dst k m short
    obtain ⟨out,g,diff⟩ := WideOperation.sub v dst p work
    rw [gross.eq,gross.other tmp sep,cost.eq,CollectAmounts.difference,closed,size] at diff
    have written := gross.append diff
    rw [PlacementClose.realized,ite_eq_left (decision.mpr opposite),
      PlacementRealized.close ok sign opposite m.toNat]
    refine ⟨out,?_,written.eq,fun j x y => (written.keep j x).trans (cost.keep j y),
      written.level.trans cost.level,written.quiet.trans cost.quiet⟩
    rw [bind a,bind e]
    exact g
  · have none : PlacementPreview.realized l qty ((m.toNat : Int)*quantum) = 0 := by
      simp only [PlacementPreview.realized,ite_eq_right opposite]
    obtain ⟨out,op,done⟩ := WideOperation.set s dst 0 0
    rw [PlacementClose.realized,ite_eq_right (mt decision.mp opposite),none]
    exact ⟨out,op,done.eq,fun j h _ => done.keep j h,done.level,done.quiet⟩

end Program.PlacementCloseRun
