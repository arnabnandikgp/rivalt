import ReleaseMoney

namespace Program.ReleaseFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts CashEntry OwnerImage OwnerEvents
open ReleasePayStore ReleaseMoney

/-! The final movement observes both updated balances, the new parent
revision, the same owner and the original clock slot. -/
def run (ma ip ctx lp n left right : Ptr) : SolanaM Unit := do
  ReleasePayStore.pay (AccountView.dataPtr ma) (AccountView.dataPtr ip) left right
  ReleaseLedger.run ctx lp
  Owner.emit ma ip ma n 2

def event (o m p : Raw) (slot n left right seq : Ptr) :=
  movement (OwnerPay.event o m p slot 2 n seq left right false)

structure Post (s t : SvmState) (ma ip lp slot n left right seq : Ptr) (o m p out : Raw) : Prop where
  margin : BytesAt t (AccountView.dataPtr ma) (parent m right seq).data
  pos : BytesAt t (AccountView.dataPtr ip) (position p left).data
  ledger : BytesAt t lp out.data
  size : out.data.length = 76
  trace : traceOf t = traceOf (OwnerTriple.logged s [event o m p slot n left right seq])
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    ¬ inSpanNat (AccountView.dataPtr ma) 1698 j →
    ¬ inSpanNat (AccountView.dataPtr ip) 157 j → ¬ inSpanNat lp 76 j → t.mem j = s.mem j

variable {s t u : SvmState} {ma ip ctx lp slot n left right seq : Ptr} {o m p l out : Raw}
    {amount : Nat} (h : ReleaseMoney.Input s ma ip ctx lp slot o m p l amount)

include h in
theorem logged (ok : Paid s t ma ip left right seq m p) (post : ReleaseLedger.Post t u lp out) (n : Ptr) :
    ∃ v, Owner.emit ma ip ma n 2 u = .ok () v ∧ Post s v ma ip lp slot n left right seq o m p out := by
  have prep := header h ok post
  obtain ⟨x,y⟩ := balances h ok post
  have vals := values h.cash.ms h.cash.ps h.owner left right seq
  have ready := OwnerPay.inputs prep x y vals n
  obtain ⟨v,op,done⟩ := OwnerEmit.emitted ready
  have low := prep.p
  have high := h.sep
  have yes : u.stackSp.toNat ≤ lp.toNat := by omega
  refine ⟨v,op,FundEvent.move x (fun j ge _ => done.keep j (Nat.le_trans prep.m ge)),
    FundEvent.move y (fun j ge _ => done.keep j (Nat.le_trans prep.p ge)),
    FundEvent.move post.image (fun j ge _ => done.keep j (Nat.le_trans yes ge)),post.size,
    done.trace.trans (OwnerEmit.loggedTrace _ prep.trace),?_⟩
  intro j ge A B C
  obtain ⟨sz,len⟩ := lengths h.cash.ms h.cash.ps left right seq
  exact (done.keep j (Nat.le_trans prep.le ge)).trans
    ((post.frame j C).trans (ok.both.frame j (by rw [sz];exact A) (by rw [len];exact B)))

include h in
theorem finish (left right n : Ptr) :
    match Transfer.next (word m 101), Venue.Release.credit l amount with
    | some seq, some ledger => ∃ t, run ma ip ctx lp n left right s = .ok () t ∧
        Post s t ma ip lp slot n left right seq o m p ledger
    | _, _ => ∃ t, run ma ip ctx lp n left right s = .err 6010 t ∧ traceOf t = traceOf s := by
  cases next : Transfer.next (word m 101) with
  | none =>
    obtain ⟨t,op,post⟩ := exhausted h.cash left right next
    exact ⟨t,by rw [run,CollectSequence.refused op],post.quiet⟩
  | some seq =>
    obtain ⟨t,op,both,level⟩ := commit h.cash left right next
    have paid : Paid s t ma ip left right seq m p := ⟨both,level⟩
    have credit := ReleaseLedger.result (ReleaseMoney.ledger h paid)
    cases step : Venue.Release.credit l amount with
    | none =>
      rw [step] at credit
      exact ⟨t,by rw [run,CollectSequence.bind op,CollectSequence.refused credit],both.quiet⟩
    | some ledger =>
      rw [step] at credit
      obtain ⟨u,go,post⟩ := credit
      obtain ⟨v,emit,done⟩ := logged h paid post n
      exact ⟨v,by rw [run,CollectSequence.bind op,CollectSequence.bind go];exact emit,done⟩

include h in
theorem receipt (op : run ma ip ctx lp n left right s = .ok () t) :
    ∃ seq ledger, Transfer.next (word m 101) = some seq ∧ Venue.Release.credit l amount = some ledger ∧
      Post s t ma ip lp slot n left right seq o m p ledger := by
  have result := finish h left right n
  cases a : Transfer.next (word m 101) <;> cases b : Venue.Release.credit l amount <;>
    rw [a,b] at result <;> obtain ⟨u,step,post⟩ := result <;> rw [op] at step
  all_goals first | contradiction | cases step;exact ⟨_,_,rfl,rfl,post⟩

end Program.ReleaseFinish
