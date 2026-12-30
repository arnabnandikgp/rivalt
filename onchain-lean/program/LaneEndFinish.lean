import LaneEndLogInput

namespace Program.LaneEndFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndRule Governance
variable {budget : Raw} {y : State} {prior seq : Nat} {ledger : LaneEndCredit.Ledger} {k : Bool}
    (ok : settle (initial budget ma lane pos prior seq ledger) k = some y)
open FundBuffer LaneEndBudgetFields LaneEndField
variable {m l p b : Ptr}
open LaneEndLogInput
open AccountView (dataPtr keyPtr)
open LaneEndEvents (budgetEvent moved)
variable (h : Ready s b m l p budget ma lane pos y)

theorem kept {q : Ptr} {xs : Bytes} (im : Source s q xs) (low : t.stackSp.toNat ≤ s.stackSp.toNat)
    (frame : OwnerScratch.Below s t t.stackSp) : Source t q xs :=
  ⟨OwnerScratch.keepInput im.image im.above frame,Nat.le_trans low im.above⟩

include h ok

theorem budgetAfter (same : t.slot = s.slot) (frame : OwnerScratch.Below s t t.stackSp)
    (level : t.stackSp.toNat = s.stackSp.toNat ∨ t.stackSp.toNat+240 = s.stackSp.toNat) :
    ∃ u, LaneEnd.logBudget b (dataPtr m) l t = .ok () u ∧
      GovernEmit.Emits t u (budgetEvent s.slot budget ma lane pos y) := by
  have lower := h.room
  have upper := h.under
  have aligned := h.aligned
  have low : t.stackSp.toNat ≤ s.stackSp.toNat := by omega
  have bs := (capacity h.bs (Nat.lt_of_le_of_lt (LaneEndEffect.budget ok).2.2.2
    (OwnerDelegate.readBound budget.data 60 8))).1
  have inputs : LaneEndBudgetLog.Inputs t b (dataPtr m) l (writeBudget budget y) (writeMargin ma y)
      (writeLane lane y) :=
    ⟨kept h.margin low frame,kept h.book low frame,kept h.laneKey low frame,kept h.capacity low frame,
      h.afterM,h.afterL,bs,by omega,by omega,by omega⟩
  obtain ⟨u,done,result⟩ := LaneEndBudgetLog.run inputs
  rw [same,matchesHost _ ok h.bs h.ms h.ls h.afterM h.afterL h.linked] at result
  exact ⟨u,done,result⟩

def finalEvents (slot : Ptr) (budget ma lane pos : Raw) (x y : State) :=
  (if x.money.lane = 0 then [] else [moved slot ma pos x y]) ++ [budgetEvent slot budget ma lane pos y]

theorem finish {n : Ptr} (amount : n.toNat = read pos.data 45 8) :
    ∃ u, LaneEndSteps.finish b m l p n s = .ok () u ∧
      traceOf u = traceOf (OwnerTriple.logged s
        (finalEvents s.slot budget ma lane pos (initial budget ma lane pos prior seq ledger) y)) ∧
      OwnerScratch.Below s u u.stackSp := by
  let x := initial budget ma lane pos prior seq ledger
  have cash : n.toNat = x.money.lane := amount
  unfold LaneEndSteps.finish
  by_cases nz : n > 0
  · have nonzero : x.money.lane ≠ 0 := by
      rw [← cash]
      exact Nat.ne_of_gt (UInt64.lt_iff_toNat_lt.mp nz)
    obtain ⟨t,sent,emit⟩ := OwnerEmit.emitted (movement ok h)
    change Owner.emit m p m (UInt64.ofNat x.money.lane) 2 s = _ at sent
    rw [← cash,UInt64.ofNat_toNat] at sent
    have depth := LaneEndLevel.movement sent
    have room := h.room
    have level : t.stackSp.toNat+240 = s.stackSp.toNat := by
      rw [depth,u64_sub_toNat_noWrap (by change 240 ≤ _;omega),show (240:Ptr).toNat = 240 by rfl]
      omega
    have stamp : t.slot = s.slot := congrArg (fun z => z.2.1) emit.trace
    obtain ⟨u,done,log⟩ := budgetAfter ok h stamp ⟨rfl,emit.keep⟩ (.inr level)
    refine ⟨u,?_,?_,rfl,fun q hi => (log.keep q (by omega)).trans (emit.keep q hi)⟩
    · rw [ite_eq_left nz,MakerClock.bind sent]
      exact done
    · change traceOf u = traceOf (OwnerTriple.logged s (finalEvents s.slot budget ma lane pos x y))
      rw [log.trace,OwnerEmit.loggedTrace _ emit.trace,finalEvents,ite_eq_right nonzero]
      simp only [OwnerTriple.logged,List.map_append,List.append_assoc]
      rfl
  · have zero : x.money.lane = 0 := by
      rw [← cash]
      change ¬ (0:UInt64) < n at nz
      rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_zero] at nz
      omega
    obtain ⟨u,done,log⟩ := budgetAfter ok h (t:=s) rfl ⟨rfl,fun _ _ => rfl⟩ (.inl rfl)
    refine ⟨u,?_,?_,rfl,log.keep⟩
    · rw [ite_eq_right nz]
      exact done
    · change traceOf u = traceOf (OwnerTriple.logged s (finalEvents s.slot budget ma lane pos x y))
      rw [finalEvents,ite_eq_left zero]
      exact log.trace

end Program.LaneEndFinish
