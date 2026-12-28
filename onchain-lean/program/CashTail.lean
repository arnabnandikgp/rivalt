import CashOutput

namespace Program.CashTail
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts CashEntry OwnerImage OwnerEvents FundSpec CashPlan ObserveWrite CashStore OwnerEmit

def tail (ma lp vp wa n old : Ptr) (w : Bool) : SolanaM Unit := do
  Cash.commit ma lp vp (delta n w) (expected old n w)
  CashFields.movement ma wa n w

structure Effect (s t : SvmState) (ma lp : Ptr) (m l : Raw) (c : Context)
    (n : Ptr) (w : Bool) (b : Balances) : Prop where
  margin : BytesAt t (AccountView.dataPtr ma) (CashStore.margin m b)
  ledger : BytesAt t lp (writeLedger l.data b)
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬inSpanNat (AccountView.dataPtr ma) 1698 j →
    ¬inSpanNat lp 76 j → t.mem j = s.mem j
  trace : traceOf t = traceOf (OwnerTriple.logged s [CashWire.movement (event c s.slot n w b)])

variable {s t : SvmState} {ma lp vp wa wallet vault : Ptr} {m l : Raw} {c : Context} {b : Balances}

theorem run (h : Images s (AccountView.dataPtr ma) lp m l b)
    (v : CashOutput.View s ma lp wa c m wallet) (n old : Ptr) (w : Bool)
    (pre : old = b.funds.vault) (reload : s.readU64 (vp+64) = vault) :
    Spec s (tail ma lp vp wa n old w) (vault = expected b.funds.vault n w ∧ Counters b)
      (fun t => Effect s t ma lp m l c n w (post b n w wallet)) := by
  have steps := CashCommit.run h n w wallet old vault pre reload
  have iff : ((vault = expected b.funds.vault n w ∧ Counters b) ∧ True) =
      (vault = expected b.funds.vault n w ∧ Counters b) := propext (and_iff_left trivial)
  rw [← iff,tail]
  apply steps.seq
  intro u _ stores
  have fields := CashOutput.stored v h.ms h.ls stores rfl
  obtain ⟨post,op,emits⟩ := CashFields.run fields n w
  apply build op
  have low := v.margin.above
  have mid := v.mid
  have below := v.low
  have above (j : Ptr) (hj : s.stackSp.toNat ≤ j.toNat) :
      post.mem j = u.mem j := emits.keep _ (by rw [stores.level];exact hj)
  have same := stores.quiet
  simp only [traceOf,Prod.mk.injEq] at same
  have trace := emits.trace
  rw [same.2.1] at trace
  refine ⟨FundEvent.move stores.ma (fun j lo _ => above j (by omega)),?_,?_,
    trace.trans (loggedTrace _ stores.quiet)⟩
  · rw [CashLedger.render h]
    exact FundEvent.move stores.la (fun j lo _ => above j (by omega))
  · intro j hi a b
    exact (above _ hi).trans (stores.keep _ a b)

theorem result (h : Images s (AccountView.dataPtr ma) lp m l b)
    (v : CashOutput.View s ma lp wa c m wallet) (n old : Ptr) (w : Bool)
    (pre : old = b.funds.vault) (reload : s.readU64 (vp+64) = vault)
    (ready : Ready b n w) {fetch : Unit → Response}
    (reply : (fetch ()).reloaded = some (wallet,vault)) (clock : (fetch ()).clock = some s.slot) :
    Spec s (tail ma lp vp wa n old w) (∃ out, CashEntry.finish b n w fetch = some (out,s.slot))
      (fun t => ∃ out, CashEntry.finish b n w fetch = some (out,s.slot) ∧ Effect s t ma lp m l c n w out) := by
  apply (run h v n old w pre reload).map
  · simp only [CashPlan.result reply,ready,clock,true_and,exists_and_left]
    simp
  · rintro u ⟨eq,inc⟩ eff
    exact ⟨_,(CashPlan.result reply).mpr ⟨ready,eq,inc,clock,rfl⟩,eff⟩

end Program.CashTail
