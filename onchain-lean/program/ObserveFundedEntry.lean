import ObserveMarkFinish

namespace Program.ObserveFundedEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveMarkRoute

/-! A signed funded refresh writes both the snapshot and the funding record. -/

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (x : Slots)
    (e : Env) (lookup : Derive) (d m st a b f : Raw) : Prop where
  serialized : ValidSerializedInput (start s) i xs len
  wide : 8 ≤ len
  count : xs.length = 6
  eq : slots i xs 5 len = x
  bytes : BytesAt s (OwnerPair.message i xs) sixTag
  read : ObserveAccess.Reader (start s) x.d x.m x.st x.a x.pid e d m st a
  funding : ∀ t, auth x 2 (start s) = .ok () t → ObserveFundRead.View t x.m x.fund x.pid e m b
  source : ∀ t u, auth x 2 (start s) = .ok () t → fund x t = .ok () u →
    ObserveRefresh.Linked u (AccountView.dataPtr x.m) (AccountView.dataPtr x.st)
      (AccountView.dataPtr x.a) x.feed (ptr s) e lookup m st a f
  sep : (AccountView.dataPtr x.a).toNat+243 ≤ (AccountView.dataPtr x.fund).toNat

def Host (e : Env) (lookup : Derive) (d m st a b f r : Raw) (ev : Bytes) :=
  Observation.dispatch e ObserveFeed.oracle lookup sixTag [d,m,st,a,b,f] =
    some ([d,m,st,r,Observation.retain e r b,f],[ev])

theorem host (e : Env) (lookup : Derive) (d m st a b f r : Raw) (ev : Bytes) :
    Host e lookup d m st a b f r ev ↔ ObserveAccess.Readable e d m st a 2 ∧
      (Observation.funding e m b ∧ b.account.writable = true) ∧
      Observation.refresh e ObserveFeed.oracle lookup m st a f = some (r,ev) := by
  simp [Host,ObserveAccess.Readable,Observation.dispatch,guard,Option.bind_eq_some_iff,
    sixTag,Prod.exists,and_assoc]
  intros
  constructor
  · rintro ⟨_,_,ok,rfl,_,rfl⟩;exact ok
  · intro ok;exact ⟨_,_,ok,rfl,rfl,rfl⟩

variable {s post : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {x : Slots}
    {e : Env} {lookup : Derive} {d m st a b f : Raw}

def Effects (s post : SvmState) (x : Slots) (e : Env) (lookup : Derive) (d m st a b f : Raw) :=
  ∃ r ev, Host e lookup d m st a b f r ev ∧ ObserveMarkFinish.Effects s post
    (AccountView.dataPtr x.a) (AccountView.dataPtr x.fund) (ptr s) r (Observation.retain e r b) ev

theorem committed (h : Linked s i xs len x e lookup d m st a b f)
    (ok : Observe.entry i s = .ok () post) : Effects s post x e lookup d m st a b f := by
  rw [six h.serialized h.wide h.count h.bytes,h.eq,sixRun] at ok
  obtain ⟨t,u,v,pre,cfg,mark,last⟩ := ok
  have rule := ObserveAccess.readable h.read 2
  have adm := rule.iff.mp ⟨t,pre⟩
  have src := h.source t u pre cfg
  have info := h.funding t pre
  have valid := (ObserveFundRead.checked info).iff.mp ⟨u,cfg⟩
  obtain ⟨r,ev,yes,out⟩ := ObserveRefresh.committed src (sameId adm) mark
  obtain ⟨z,step,result⟩ := ObserveMarkFinish.complete (rule.frame t pre) info cfg out
    (ObserveRefresh.nonnegative yes) (by have := src.stateHigh;have := src.layout.state;omega) h.sep
  rw [last] at step
  cases step
  exact ⟨r,ev,(host ..).mpr ⟨adm,valid,yes⟩,result⟩

theorem accepted (h : Linked s i xs len x e lookup d m st a b f) :
    (∃ post, Observe.entry i s = .ok () post) ↔ ∃ r ev, Host e lookup d m st a b f r ev := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨r,ev,yes,_⟩ := committed h ok
    exact ⟨r,ev,yes⟩
  · rintro ⟨r,ev,yes⟩
    obtain ⟨adm,valid,decision⟩ := (host ..).mp yes
    have rule := ObserveAccess.readable h.read 2
    obtain ⟨t,pre⟩ := rule.iff.mpr adm
    have info := h.funding t pre
    obtain ⟨u,cfg⟩ := (ObserveFundRead.checked info).iff.mpr valid
    have src := h.source t u pre cfg
    obtain ⟨v,mark,out⟩ := ObserveRefresh.complete src (sameId adm) decision
    obtain ⟨post,last,_⟩ := ObserveMarkFinish.complete (rule.frame t pre) info cfg out
      (ObserveRefresh.nonnegative decision) (by have := src.stateHigh;have := src.layout.state;omega) h.sep
    refine ⟨post,?_⟩
    rw [six h.serialized h.wide h.count h.bytes,h.eq,sixRun]
    exact ⟨t,u,v,pre,cfg,mark,last⟩

def Receipt (s : SvmState) (x : Slots) (e : Env) (lookup : Derive) (d m st a b f : Raw)
    (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => (¬ ∃ r ev, Host e lookup d m st a b f r ev) ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post x e lookup d m st a b f

theorem receipt (link : Linked s i xs len x e lookup d m st a b f) :
    Receipt s x e lookup d m st a b f (Observe.entry i s) := by
  cases step : Observe.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.ObserveFundedEntry
