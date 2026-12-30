import FundFinish

namespace Program.FundFinalAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

structure Slots where
  d : Ptr
  m : Ptr
  a : Ptr
  f : Ptr
  x : Ptr
  msg : Ptr
  pid : Ptr

structure Rows where
  d : Raw
  m : Raw
  a : Raw
  f : Raw
  x : Raw

abbrev dom (p : Slots) := Create.domainRecord p.d p.pid
abbrev snapshot (p : Slots) := Fund.snapshot p.d p.m p.a p.pid
abbrev records (p : Slots) := Fund.accounts p.m p.f p.x p.pid

def marketOp (p : Slots) : SolanaM Unit := do
  Create.marketRecord p.m p.pid
  requireKeyEq (AccountView.dataPtr p.m+10) (AccountView.keyPtr p.d)

def writes (p : Slots) : SolanaM Unit := do
  requireWritable p.a
  requireWritable p.f

def admit (p : Slots) : SolanaM Unit := do
  dom p
  marketOp p
  snapshot p
  records p
  writes p

def Allowed (e : Env) (y : Rows) :=
  domain e y.d = true ∧ market e y.d y.m = true ∧
    (risk e y.d y.m y.a = true ∧ byte y.a 10 = 2) ∧ FundAccounts.Allowed e y.m y.f y.x ∧
    y.a.account.writable = true ∧ y.f.account.writable = true

structure Images (s : SvmState) (p : Slots) (e : Env) (y : Rows) : Prop where
  id : Address.Stored s p.pid e.runtime.clearing
  d : Image s p.d y.d
  m : Image s p.m y.m
  a : Image s p.a y.a
  f : Image s p.f y.f
  x : Image s p.x y.x
  ds : y.d.data.length = 82
  ms : y.m.data.length = 83
  asize : y.a.data.length = 243
  fs : y.f.data.length = 283
  xs : y.x.data.length = 150

structure Responses (s : SvmState) (p : Slots) (e : Env) (y : Rows) : Prop where
  d : Derives e y.d [[100,111,109,97,105,110],field y.d 10 2]
    (GovernLookup.domainResult s p.d p.pid)
  m : ∀ u, dom p s = .ok () u → Derives e y.m [[109,97,114,107,101,116],field y.m 42 4]
    (GovernLookup.marketResult u p.m p.pid)
  a : ∀ u, dom p s = .ok () u → ∀ v, marketOp p u = .ok () v →
    Derives e y.a (GovernRisk.seeds y.d y.m) (GovernLookup.riskResult v p.d p.m p.a p.pid)
  fx : ∀ u, dom p s = .ok () u → ∀ v, marketOp p u = .ok () v → ∀ w, snapshot p v = .ok () w →
    FundLookup.Responses w p.m p.f p.x p.pid e y.m y.f y.x

variable {s : SvmState} {p : Slots} {e : Env} {y : Rows}

theorem listed (h : CreateLayoutGuard.Market s p.m p.pid e y.m)
    (key : Address.Stored s (AccountView.keyPtr p.d) y.d.account.key) :
    Spec s (marketOp p s) 88 (market e y.d y.m = true) := by
  have step (t : SvmState) (_ : Create.marketRecord p.m p.pid s = .ok () t) (fr : Frame s t 88) :
      Spec t (requireKeyEq (AccountView.dataPtr p.m+10) (AccountView.keyPtr p.d) Err.invalidAccountData t) 0
        (CashWire.key y.m 10 = y.d.account.key) := by
    apply asSpec
    intro u
    rw [requireKeyEq_ok_iff]
    exact and_congr (linked (after h.info fr) (keyAfter key fr) 10 (by rw [h.size];decide)) Iff.rfl
  apply GovernCheck.change (combine (CreateLayoutGuard.listed h) step)
  simp only [Governance.market,Bool.and_eq_true,beq_iff_eq]
  rfl

theorem writeFlags (a : Image s p.a y.a) (f : Image s p.f y.f) :
    Spec s (writes p s) 0 (y.a.account.writable = true ∧ y.f.account.writable = true) := by
  have left : (¬s.mem (p.a+ABI.accIsWritableOffset) = 0) ↔ y.a.account.writable = true := a.writable
  have right : (¬s.mem (p.f+ABI.accIsWritableOffset) = 0) ↔ y.f.account.writable = true := f.writable
  apply asSpec
  intro t
  simp [writes,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,left,and_assoc]
  grind

theorem checked (h : Images s p e y) (adr : Responses s p e y) (room : 376 ≤ s.stackSp.toNat) :
    Spec s (admit p s) 376 (Allowed e y) := by
  have d : Spec s (dom p s) 88 (domain e y.d = true) :=
    CreateMargin.checked ⟨h.d,h.ds,h.id,by omega,adr.d⟩
  refine combine (b := 288) d ?_
  intro u one fr
  have lu := fr.level
  have m : CreateLayoutGuard.Market u p.m p.pid e y.m :=
    ⟨after h.m fr,keyAfter h.id fr,h.ms,by omega,adr.m u one⟩
  refine combine (b := 200) (listed (p := p) (y := y) m (keyAfter h.d.info.address fr)) ?_
  intro v two fv
  have f := compose fr fv
  have lv := f.level
  have a : ObserveAccess.Risk v p.d p.m p.a p.pid e y.d y.m y.a :=
    ⟨after h.a f,after h.m f,keyAfter h.d.info.address f,keyAfter h.id f,h.asize,h.ms,by omega,
     adr.a u one v two⟩
  refine combine (b := 88) (FundSnapshot.snapshot a) ?_
  intro w three fw
  have g := compose f fw
  have lw := g.level
  have inputs : FundAccounts.View w p.m p.f p.x p.pid e y.m y.f y.x :=
    ⟨after h.f g,after h.x g,keyAfter h.id g,keyAfter h.m.info.address g,
      h.fs,h.xs,by omega,adr.fx u one v two w three⟩
  refine combine (b := 0) (FundAccounts.checked inputs) ?_
  intro z _ fz
  exact writeFlags (p := p) (y := y) (after h.a (compose g fz)) (after h.f (compose g fz))

end Program.FundFinalAdmission
