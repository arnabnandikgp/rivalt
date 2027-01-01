import LaneEndTailKeys

namespace Program.LaneEndTail
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndRule Governance
variable {budget : Raw} {y : State} {prior seq : Nat} {ledger : LaneEndCredit.Ledger} {k : Bool}
    (ok : settle (initial budget ma lane pos prior seq ledger) k = some y)
open FundBuffer LaneEndBudgetFields LaneEndField
variable {m l p b : Ptr}
open LaneEndFrame LaneEndAdvance LaneEndFunding LaneEndTransition
open AccountView (dataPtr keyPtr)
variable {d : Loc} {before : LaneEndMoney.Money} {paid : LaneEndCredit.Ledger}
open LaneEndTailKeys LaneEndFinish
variable (h : Setup s b m l p d ma lane pos) (fund : Funded ma pos before paid)
    (start : Input s b d budget (credited ma before) lane (drained pos))
    (live : byte pos 44 = 0)
    (eligible : withdrawable (initial budget ma lane pos prior seq ledger) k = true)
    (money : (initial budget ma lane pos prior seq ledger).money = before)

structure Commit (s u : SvmState) (b : Ptr) (d : Loc) (budget ma lane pos : Raw) (x y : State) : Prop where
  allocation : BytesAt u b (writeBudget budget y).data
  margin : At u d.m 1698 (writeMargin ma y)
  book : At u d.l 191 (writeLane lane y)
  position : At u d.p 157 (writePos pos y)
  outside : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    ¬inSpanNat b 76 j → ¬inSpanNat d.m 1698 j → ¬inSpanNat d.l 191 j → ¬inSpanNat d.p 157 j →
    u.mem j = s.mem j
  trace : traceOf u = traceOf (OwnerTriple.logged s (finalEvents s.slot budget ma lane pos x y))

theorem logs {xs : List Bytes} (eq : traceOf t = traceOf s) :
    traceOf (OwnerTriple.logged t xs) = traceOf (OwnerTriple.logged s xs) := by
  simp only [traceOf,Prod.mk.injEq] at eq
  simp only [OwnerTriple.logged,traceOf,Prod.mk.injEq]
  grind

include h
theorem parts (k : Bool) :
    LaneEndSteps.tail b m l p k s =
      (transition b d k >>= fun _ => LaneEndSteps.finish b m l p (s.readU64 (d.p+45))) s := by
  rw [LaneEndTransition.transition,GovernRole.assoc,h.owner,h.book,h.isolate]
  rfl

include fund start live eligible money
theorem success (done : settle (initial budget ma lane pos prior seq ledger) k = some y) :
    ∃ u, LaneEndSteps.tail b m l p k s = .ok () u ∧
      Commit s u b d budget ma lane pos (initial budget ma lane pos prior seq ledger) y := by
  obtain ⟨t,run,out⟩ := LaneEndTransition.accepted fund start live eligible money done
  have input := ready h fund start run out
  have amount : (s.readU64 (d.p+45)).toNat = read pos.data 45 8 := by
    have size := start.position.size
    exact (read64 start.position.image 45 (by omega)).trans
      ((LaneEndFunding.amount fund).1.trans fund.principal.symm)
  obtain ⟨u,op,tr,frame⟩ := finish done input amount
  have stamp : t.slot = s.slot := congrArg (fun z => z.2.1) out.quiet
  rw [stamp,logs out.quiet] at tr
  have eq := congrArg UInt64.toNat (LaneEndLevel.silent _ _ _ run)
  have hi := h.high
  have f := d.first
  have g := d.second
  have bs := start.prior
  refine ⟨u,?_,OwnerScratch.keepInput out.allocation (by omega) frame,
    ⟨OwnerScratch.keepInput out.margin.image (by omega) frame,out.margin.size⟩,
    ⟨OwnerScratch.keepInput out.book.image (by omega) frame,out.book.size⟩,
    ⟨OwnerScratch.keepInput out.position.image (by omega) frame,out.position.size⟩,?_,tr⟩
  · rw [parts h,MakerClock.bind run];exact op
  · intro j above nb nm nl np
    exact (frame.keep j (by omega)).trans (out.outside j nb nm nl np)

theorem refusal (no : settle (initial budget ma lane pos prior seq ledger) k = none) :
    ∃ c t, LaneEndSteps.tail b m l p k s = .err c t ∧ (c = 6009 ∨ c = 6010) ∧
      traceOf t = traceOf s ∧ OwnerReceipt.visible s (.err c t) = s := by
  obtain ⟨c,t,e,quiet,rollback⟩ := (LaneEndTransition.refused fund start live eligible money).mp no
  have res := LaneEndTransition.receipt fund start live eligible money
  rw [e,LaneEndTransition.Receipt] at res
  exact ⟨c,t,(parts h k).trans (LaneEndCounter.fail e _),res.2.1,quiet,rollback⟩

theorem decision :
    (∃ u, LaneEndSteps.tail b m l p k s = .ok () u) ↔
      ∃ y, settle (initial budget ma lane pos prior seq ledger) k = some y := by
  constructor
  · rintro ⟨u,op⟩
    cases e : settle (initial budget ma lane pos prior seq ledger) k with
    | none =>
      obtain ⟨_,_,no,_⟩ := refusal h fund start live eligible money e
      rw [op] at no
      contradiction
    | some y => exact ⟨y,rfl⟩
  · rintro ⟨y,ok⟩
    obtain ⟨u,op,_⟩ := success h fund start live eligible money ok
    exact ⟨u,op⟩

end Program.LaneEndTail
