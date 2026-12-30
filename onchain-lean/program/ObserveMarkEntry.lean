import ObserveMarkRoute

namespace Program.ObserveMarkEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveMarkRoute

/-! A signed refresh without a funding account. -/

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (x : Slots)
    (e : Env) (lookup : Derive) (d m st a f : Raw) : Prop where
  serialized : ValidSerializedInput (start s) i xs len
  wide : 8 ≤ len
  count : xs.length = 5
  eq : slots i xs 4 len = x
  bytes : BytesAt s (OwnerPair.message i xs) fiveTag
  read : ObserveAccess.Reader (start s) x.d x.m x.st x.a x.pid e d m st a
  source : ∀ t, auth x 1 (start s) = .ok () t →
    ObserveRefresh.Linked t (AccountView.dataPtr x.m) (AccountView.dataPtr x.st)
      (AccountView.dataPtr x.a) x.feed (ptr s) e lookup m st a f

def Host (e : Env) (lookup : Derive) (d m st a f r : Raw) (ev : Bytes) :=
  Observation.dispatch e ObserveFeed.oracle lookup fiveTag [d,m,st,a,f] = some ([d,m,st,r,f],[ev])

theorem host (e : Env) (lookup : Derive) (d m st a f r : Raw) (ev : Bytes) :
    Host e lookup d m st a f r ev ↔ ObserveAccess.Readable e d m st a 1 ∧
      Observation.refresh e ObserveFeed.oracle lookup m st a f = some (r,ev) := by
  simp [Host,ObserveAccess.Readable,Observation.dispatch,guard,Option.bind_eq_some_iff,
    fiveTag,Prod.exists,and_assoc]

variable {s post : SvmState} {i len : Ptr} {xs : List SerializedAccSpec} {x : Slots}
    {e : Env} {lookup : Derive} {d m st a f : Raw}

def Effects (s post : SvmState) (x : Slots) (e : Env) (lookup : Derive) (d m st a f : Raw) :=
  ∃ r ev, Host e lookup d m st a f r ev ∧
    ObservePublish.Effect s post (AccountView.dataPtr x.a) (ptr s) e.clock r ev

theorem committed (h : Linked s i xs len x e lookup d m st a f)
    (ok : Observe.entry i s = .ok () post) : Effects s post x e lookup d m st a f := by
  rw [five h.serialized h.wide h.count h.bytes,h.eq,fiveRun] at ok
  obtain ⟨t,pre,last⟩ := ok
  have rule := ObserveAccess.readable h.read 1
  have adm := rule.iff.mp ⟨t,pre⟩
  obtain ⟨r,ev,yes,out⟩ := ObserveRefresh.committed (h.source t pre) (sameId adm) last
  exact ⟨r,ev,(host ..).mpr ⟨adm,yes⟩,lifted (rule.frame t pre) out⟩

theorem accepted (h : Linked s i xs len x e lookup d m st a f) :
    (∃ post, Observe.entry i s = .ok () post) ↔ ∃ r ev, Host e lookup d m st a f r ev := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨r,ev,yes,_⟩ := committed h ok
    exact ⟨r,ev,yes⟩
  · rintro ⟨r,ev,yes⟩
    obtain ⟨adm,decision⟩ := (host ..).mp yes
    obtain ⟨t,pre⟩ := (ObserveAccess.readable h.read 1).iff.mpr adm
    obtain ⟨post,last,_⟩ := ObserveRefresh.complete (h.source t pre) (sameId adm) decision
    refine ⟨post,?_⟩
    rw [five h.serialized h.wide h.count h.bytes,h.eq,fiveRun]
    exact ⟨t,pre,last⟩

def Receipt (s : SvmState) (x : Slots) (e : Env) (lookup : Derive) (d m st a f : Raw)
    (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => (¬ ∃ r ev, Host e lookup d m st a f r ev) ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post x e lookup d m st a f

theorem receipt (link : Linked s i xs len x e lookup d m st a f) :
    Receipt s x e lookup d m st a f (Observe.entry i s) := by
  cases step : Observe.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.ObserveMarkEntry
