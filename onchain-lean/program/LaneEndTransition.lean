import LaneEndMoved

namespace Program.LaneEndTransition
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame
variable {d : Loc} {x : Raw}
open LaneEndAdvance LaneEndSerialize
open LaneEndCredit
open LaneEndMoney (Money credit)
variable {b : Ptr} {budget : Raw} {before : Money} {paid : Ledger}
open LaneEndFunding
variable (h : Funded ma pos before paid)
    (start : Input s b d budget (credited ma before) lane (drained pos))

open LaneEndRule (settle State)
open LaneEndMoved (Moved)

def transition (b : Ptr) (d : Loc) (k : Bool) : SolanaM Unit := do
  LaneEndPrincipal.move d.m d.p
  LaneEnd.advance b d.m d.l d.p k

def Receipt (s : SvmState) (b : Ptr) (d : Loc) (budget ma lane pos : Raw) (x : State) (k : Bool) :
    SvmStep Unit → Prop
  | .ok _ post => ∃ y, settle x k = some y ∧
      Effect s post b d (writeBudget budget y) (writeMargin ma y) (writeLane lane y) (writePos pos y)
  | .err c post => settle x k = none ∧ (c = 6009 ∨ c = 6010) ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (.err c post) = s

theorem compose {ma' pos' b' l' m' p' : Raw}
    (f : Moved s t d ma' pos') (out : Effect t u b d b' m' l' p') :
    Effect s u b d b' m' l' p' := by
  refine ⟨out.allocation,out.margin,out.book,out.position,?_,out.quiet.trans f.quiet⟩
  intro j nb nm nl np
  exact (out.outside j nb nm nl np).trans (f.outside j nm np)

variable {prior seq : Nat} {ledger : Ledger} {k : Bool}
    (live : byte pos 44 = 0)
    (ready : LaneEndRule.withdrawable (initial budget ma lane pos prior seq ledger) k = true)
    (money : (initial budget ma lane pos prior seq ledger).money = before)
include h start live ready money

theorem receipt :
    Receipt s b d budget ma lane pos (initial budget ma lane pos prior seq ledger) k
      (transition b d k s) := by
  unfold transition
  rcases LaneEndMoved.move h start with ⟨paidOk,v,ok,f⟩|⟨no,denied⟩
  · rw [MakerClock.bind ok]
    have nxt := LaneEndMoved.next start f
    rcases LaneEndCommit.advance (money:=LaneEndMoney.changed before paid)
        h.margin h.position live rfl rfl nxt prior seq ledger k with
      ⟨room,post,done,out⟩|⟨bad,post,failed,quiet,_⟩
    · rw [done,Receipt]
      refine ⟨_,LaneEndRule.decision.mpr ⟨ready,room,_,?_,rfl⟩,compose f out⟩
      rw [money];exact paidOk
    · rw [failed,Receipt]
      exact ⟨LaneEndRule.refused.mpr (.inr (.inr (by cases e : LaneEndRule.room _ k <;> grind))),
        .inr rfl,quiet.trans f.quiet,rfl⟩
  · rw [LaneEndCounter.fail denied,Receipt]
    exact ⟨LaneEndRule.refused.mpr (.inr (.inl (money ▸ no))),.inl rfl,rfl,rfl⟩

theorem accepted {y : State}
    (ok : settle (initial budget ma lane pos prior seq ledger) k = some y) :
    ∃ post, transition b d k s = .ok () post ∧
      Effect s post b d (writeBudget budget y) (writeMargin ma y) (writeLane lane y) (writePos pos y) := by
  have proof := receipt h start live ready money
  cases e : transition b d k s with
  | ok v post =>
    rw [e,Receipt] at proof
    obtain ⟨out,same,eff⟩ := proof
    rw [ok,Option.some.injEq] at same
    subst out
    exact ⟨post,by cases v;rfl,eff⟩
  | err c post =>
    rw [e,Receipt,ok] at proof
    cases proof.1

theorem refused :
    settle (initial budget ma lane pos prior seq ledger) k = none ↔
      ∃ code post, transition b d k s = .err code post ∧ traceOf post = traceOf s ∧
        OwnerReceipt.visible s (.err code post) = s := by
  have proof := receipt h start live ready money
  cases e : transition b d k s with
  | ok v post =>
    rw [e,Receipt] at proof
    obtain ⟨y,ok,_⟩ := proof
    simp [ok]
  | err c post =>
    rw [e,Receipt] at proof
    exact ⟨fun _ => ⟨c,post,rfl,proof.2.2⟩,fun _ => proof.1⟩

end Program.LaneEndTransition
