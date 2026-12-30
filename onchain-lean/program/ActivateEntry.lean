import ActivateInput

namespace Program.ActivateEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents ActivateAdmission ActivateRoute ActivateInput

/-! Serialized activation changes exactly the market state and risk
snapshot. Both counters advance once. Failed execution uses the
transaction-level rollback convention, including a late sequence error. -/

def Effects (s post : SvmState) (x : Slots) (e : Env) (r : Rows) (ix : Bytes) :=
  ∃ st a, Host e ix r st a ∧ ActivateWrite.Effect s post
    (AccountView.dataPtr x.st) (AccountView.dataPtr x.a) st a ∧
    ∃ n seq : UInt64, n.toNat = (rev ix).toNat+1 ∧ seq.toNat = (word r.a 230).toNat+1 ∧
      st = ActivateWrite.state r.st n ∧ a = ActivateWrite.risk r.a n seq

variable {s post : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {x : Slots}
    {e : Env} {r : Rows} {ix : Bytes}

theorem committed (h : Linked s i xs len x e r ix)
    (ok : Activate.entry i s = .ok () post) : Effects s post x e r ix := by
  obtain ⟨clean,t,pre,last⟩ := (run h post).mp ok
  have rule := ActivateAdmission.checked (h.admission clean)
  have adm := rule.iff.mp ⟨t,pre⟩
  have frame := rule.frame t pre
  obtain ⟨st,a,yes,out⟩ := ActivateTransition.committed (inputs h frame).1 last
  obtain ⟨_,_,_,n,seq,one,two,left,right⟩ := Activation.activate_iff.mp yes
  refine ⟨st,a,(host h.head h.len ..).mpr ⟨adm,yes⟩,⟨out.state,out.risk,?_,
    out.quiet.trans frame.trace⟩,n,seq,one,two,left,right⟩
  intro q high keep1 keep2
  have lev := frame.level
  rw [out.frame q (by omega) keep1 keep2,frame.keep _ high]

theorem accepted (h : Linked s i xs len x e r ix) :
    (∃ post, Activate.entry i s = .ok () post) ↔ ∃ st a, Host e ix r st a := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨st,a,yes,_⟩ := committed h ok
    exact ⟨st,a,yes⟩
  · rintro ⟨st,a,decision⟩
    obtain ⟨adm,yes⟩ := (host h.head h.len ..).mp decision
    have clean := h.keys.mpr (((Activation.counterSet ..).mp adm.2.2).1)
    have rule := ActivateAdmission.checked (h.admission clean)
    obtain ⟨t,pre⟩ := rule.iff.mpr adm
    obtain ⟨post,last,_⟩ := ActivateTransition.complete (inputs h (rule.frame t pre)).1 yes
    exact ⟨post,(run h _).mpr ⟨clean,t,pre,last⟩⟩

def Receipt (s : SvmState) (x : Slots) (e : Env) (r : Rows) (ix : Bytes)
    (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => (¬ ∃ st a, Host e ix r st a) ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post x e r ix

theorem receipt (link : Linked s i xs len x e r ix) :
    Receipt s x e r ix (Activate.entry i s) := by
  cases step : Activate.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.ActivateEntry
