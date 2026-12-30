import ActivateReserves

namespace Program.ActivateAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage GovernInput GovernCheck

structure Slots where
  g : Ptr
  p : Ptr
  d : Ptr
  m : Ptr
  st : Ptr
  a : Ptr
  ins : Ptr
  fees : Ptr
  budget : Ptr
  layout : Ptr
  c0 : Ptr
  c1 : Ptr
  c2 : Ptr
  c3 : Ptr
  msg : Ptr
  pid : Ptr

structure Rows where
  g : Raw
  p : Raw
  d : Raw
  m : Raw
  st : Raw
  a : Raw
  ins : Raw
  fees : Raw
  budget : Raw
  layout : Raw
  c0 : Raw
  c1 : Raw
  c2 : Raw
  c3 : Raw

def rows (r : Rows) (st a : Raw) :=
  [r.g,r.p,r.d,r.m,st,a,r.ins,r.fees,r.budget,r.layout,r.c0,r.c1,r.c2,r.c3]

abbrev admin (x : Slots) := ObserveAccess.authorize x.g x.p x.d x.m x.st x.pid 6004
abbrev risk (x : Slots) := Govern.risk x.d x.m x.a x.pid
abbrev insurance (x : Slots) := Activate.insurance x.m x.ins x.pid
abbrev fees (x : Slots) := Activate.lane x.m x.fees x.pid false
abbrev budget (x : Slots) := Activate.lane x.m x.budget x.pid true
abbrev layout (x : Slots) := ActivateReserves.check x.d x.m x.layout x.pid
abbrev counters (x : Slots) := ActivateCounters.check x.m x.c0 x.c1 x.c2 x.c3 x.pid

def authorize (x : Slots) : SolanaM Unit := do
  admin x
  requireWritable x.st
  risk x

structure Identity (s : SvmState) (x : Slots) (e : Env) (r : Rows) : Prop where
  root : ObserveAccess.Admin s x.g x.p x.d x.m x.st x.pid e r.g r.p r.d r.m r.st
  state : Image s x.st r.st
  snap : ∀ t, admin x s = .ok () t → ObserveAccess.Risk t x.d x.m x.a x.pid e r.d r.m r.a

def Authorized (e : Env) (r : Rows) :=
  ObserveAccess.Authorized e r.g r.p r.d r.m r.st ∧ r.st.account.writable = true ∧
    Governance.risk e r.d r.m r.a ∧ r.a.account.writable = true

variable {s : SvmState} {x : Slots} {e : Env} {r : Rows}

theorem authorized (h : Identity s x e r) : Spec s (authorize x s) 448 (Authorized e r) := by
  unfold authorize Authorized
  apply combine (b := 112) (ObserveAccess.authorized h.root 6004)
  intro u op frame
  have w (t : SvmState) : requireWritable x.st Err.invalidAccountData u = .ok () t ↔ r.st.account.writable = true ∧ t = u := by
    rw [requireWritable_ok_iff,(after h.state frame).writable]
  exact before w (ObserveAccess.snapshot (h.snap u op))

def assets (x : Slots) : SolanaM Unit := do
  insurance x
  fees x
  budget x
  layout x

structure Assets (s : SvmState) (x : Slots) (e : Env) (r : Rows) : Prop where
  insuranceView : ActivateInsurance.View s x.m x.ins x.pid e r.m r.ins
  feesView : ∀ t, insurance x s = .ok () t →
    ActivateLaneKey.View t x.m x.fees x.pid e r.m r.fees false
  budgetView : ∀ t u, insurance x s = .ok () t → fees x t = .ok () u →
    ActivateLaneKey.View u x.m x.budget x.pid e r.m r.budget true
  layoutView : ∀ t u v, insurance x s = .ok () t → fees x t = .ok () u → budget x u = .ok () v →
    ActivateReserves.Layout v x.d x.m x.layout x.pid e r.d r.m r.layout

theorem reserved (h : Assets s x e r) :
    Spec s (assets x s) 408 (Activation.reserves e r.d r.m r.ins r.fees r.budget r.layout) := by
  rw [ActivateReserves.host]
  unfold assets
  apply combine (b := 320) (ActivateInsurance.checked h.insuranceView)
  intro t i _
  apply combine (b := 208) (ActivateLane.checked (h.feesView t i))
  intro u f _
  apply combine (b := 96) (ActivateLane.checked (h.budgetView t u i f))
  intro v b _
  exact ActivateReserves.checked (h.layoutView t u v i f b)

def check (x : Slots) : SolanaM Unit := do
  authorize x
  assets x
  counters x

def Allowed (e : Env) (r : Rows) :=
  Authorized e r ∧ Activation.reserves e r.d r.m r.ins r.fees r.budget r.layout ∧
    Activation.counters e r.m [r.c0,r.c1,r.c2,r.c3]

structure View (s : SvmState) (x : Slots) (e : Env) (r : Rows) : Prop where
  identity : Identity s x e r
  reserves : ∀ t, authorize x s = .ok () t → Assets t x e r
  shards : ∀ t u, authorize x s = .ok () t → assets x t = .ok () u →
    ActivateCounters.Linked u x.m x.c0 x.c1 x.c2 x.c3 x.pid e r.m r.c0 r.c1 r.c2 r.c3

theorem checked (h : View s x e r) : Spec s (check x s) 1272 (Allowed e r) := by
  unfold check Allowed
  apply combine (b := 824) (authorized h.identity)
  intro t op _
  apply combine (b := 416) (reserved (h.reserves t op))
  intro u res _
  exact ActivateCounters.checked (h.shards t u op res)

end Program.ActivateAdmission
