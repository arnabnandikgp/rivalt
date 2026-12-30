import ObserveSaveMark

namespace Program.ObserveMarkFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents ObserveMarkRoute

/-! Join the two disjoint account writes. The single event precedes
retention and the latter leaves the event trace unchanged. -/

structure Effects (s post : SvmState) (ap fp clock : Ptr) (r fund : Raw) (ev : Bytes) : Prop where
  risk : BytesAt post ap r.data
  record : BytesAt post fp fund.data
  frame : ∀ x : Ptr, clock.toNat+40 ≤ x.toNat → ¬ inSpanNat ap 243 x → ¬ inSpanNat fp 283 x →
    post.mem x = s.mem x
  trace : traceOf post = traceOf (OwnerTriple.logged s [ev])

theorem complete {s t u v : SvmState} {x : Slots} {e : Env} {m r b : Raw} {ev : Bytes}
    (authFrame : GovernInput.Frame (start s) t 376)
    (info : ObserveFundRead.View t x.m x.fund x.pid e m b)
    (checked : fund x t = .ok () u)
    (out : ObservePublish.Effect u v (AccountView.dataPtr x.a) (ptr s) e.clock r ev)
    (pos : 0 ≤ e.clock.time) (above : (ptr s).toNat+40 ≤ (AccountView.dataPtr x.a).toNat)
    (sep : (AccountView.dataPtr x.a).toNat+243 ≤ (AccountView.dataPtr x.fund).toNat) :
    ∃ post, retain x (ptr s) v = .ok () post ∧ Effects s post (AccountView.dataPtr x.a)
      (AccountView.dataPtr x.fund) (ptr s) r (Observation.retain e r b) ev := by
  have rule := ObserveFundRead.checked info
  have frame := rule.frame u checked
  have first := lifted (GovernInput.compose authFrame frame) out
  have adm := (rule.iff.mp ⟨u,checked⟩).1
  simp only [Observation.funding,Bool.and_eq_true,decide_eq_true_eq] at adm
  have input := (GovernInput.after info.info frame).bytes
  have im : BytesAt v (AccountView.dataPtr x.fund) b.data := by
    refine ⟨input.fits,?_⟩
    intro i hi
    have fits := input.fits
    have addr : (AccountView.dataPtr x.fund+UInt64.ofNat i).toNat =
        (AccountView.dataPtr x.fund).toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    rw [out.frame _ (by omega) (by unfold inSpanNat;omega),input.data]
  obtain ⟨post,op,last⟩ := ObserveSaveMark.save (e := e) first.snap first.size im info.size
    adm.2 first.time pos (by omega) sep
  have size := first.size
  refine ⟨post,op,last.keep first.snap (.inr (by rw [size];exact sep)),last.out.data,?_,
    last.out.quiet.trans first.trace⟩
  intro y hy a f
  rw [last.out.frame y (by rw [last.full];exact f),first.frame y hy a]

end Program.ObserveMarkFinish
