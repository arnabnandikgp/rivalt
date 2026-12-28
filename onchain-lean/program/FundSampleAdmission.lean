import FundReporter

namespace Program.FundSampleAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

structure Slots where
  r : Ptr
  d : Ptr
  m : Ptr
  st : Ptr
  b : Ptr
  a : Ptr
  f : Ptr
  x : Ptr
  msg : Ptr
  pid : Ptr

structure Rows where
  r : Raw
  d : Raw
  m : Raw
  st : Raw
  b : Raw
  a : Raw
  f : Raw
  x : Raw

def rows (y : Rows) (out : Raw) := [y.r,y.d,y.m,y.st,y.b,y.a,y.f,out]

abbrev dom (p : Slots) := Create.domainRecord p.d p.pid
abbrev marketOp (p : Slots) := Observe.market p.d p.m p.st p.pid 6004
abbrev snapshot (p : Slots) := Fund.snapshot p.d p.m p.a p.pid
abbrev records (p : Slots) := Fund.accounts p.m p.f p.x p.pid
abbrev signer (p : Slots) (clk : Ptr) := Fund.reporter p.r p.d p.m p.b p.pid clk

def admit (p : Slots) : SolanaM Unit := do
  dom p
  marketOp p
  snapshot p
  records p

def Allowed (e : Env) (y : Rows) :=
  domain e y.d = true ∧ (market e y.d y.m = true ∧ state e y.m y.st = true) ∧
    (risk e y.d y.m y.a = true ∧ byte y.a 10 = 2) ∧ FundAccounts.Allowed e y.m y.f y.x

/-! Only address response agreements refer to intermediate states.
Signer, byte images, sizes and positions all refer to the original input. -/
structure Images (s : SvmState) (p : Slots) (e : Env) (y : Rows) : Prop where
  id : Address.Stored s p.pid e.runtime.clearing
  marker : s.mem p.r = ABI.nonDupMarker
  signed : s.readU8 (p.r+ABI.accIsSignerOffset) ≠ 0 ↔ y.r.signer = true
  high : s.stackSp.toNat ≤ p.r.toNat
  flag : s.stackSp.toNat ≤ (p.r+ABI.accIsSignerOffset).toNat
  reporter : Address.Stored s (AccountView.keyPtr p.r) y.r.account.key
  d : Image s p.d y.d
  m : Image s p.m y.m
  st : Image s p.st y.st
  b : Image s p.b y.b
  a : Image s p.a y.a
  f : Image s p.f y.f
  x : Image s p.x y.x
  ds : y.d.data.length = 82
  ms : y.m.data.length = 83
  ss : y.st.data.length = 51
  bs : y.b.data.length = 88
  asize : y.a.data.length = 243
  fs : y.f.data.length = 283
  xs : y.x.data.length = 150

structure Responses (s : SvmState) (p : Slots) (e : Env) (y : Rows) : Prop where
  d : Derives e y.d [[100,111,109,97,105,110],field y.d 10 2]
    (GovernLookup.domainResult s p.d p.pid)
  m : ∀ u, dom p s = .ok () u → Derives e y.m [[109,97,114,107,101,116],field y.m 42 4]
    (GovernLookup.marketResult u p.m p.pid)
  st : ∀ u, dom p s = .ok () u → ∀ t, Create.marketRecord p.m p.pid u = .ok () t →
    Derives e y.st [[109,115,116,97,116,101],field y.m 42 4] (ObserveMarket.stateResult t p.m p.st p.pid)
  a : ∀ u, dom p s = .ok () u → ∀ v, marketOp p u = .ok () v →
    Derives e y.a (GovernRisk.seeds y.d y.m) (GovernLookup.riskResult v p.d p.m p.a p.pid)
  fx : ∀ u, dom p s = .ok () u → ∀ v, marketOp p u = .ok () v → ∀ w, snapshot p v = .ok () w →
    FundLookup.Responses w p.m p.f p.x p.pid e y.m y.f y.x

variable {s : SvmState} {p : Slots} {e : Env} {y : Rows}

theorem checked (h : Images s p e y) (adr : Responses s p e y) (room : 464 ≤ s.stackSp.toNat) :
    Spec s (admit p s) 464 (Allowed e y) := by
  have d : Spec s (dom p s) 88 (domain e y.d = true) :=
    CreateMargin.checked ⟨h.d,h.ds,h.id,by omega,adr.d⟩
  refine combine (b := 376) d ?_
  intro u one fr
  have lu := fr.level
  have m : ObserveMarket.View u p.d p.m p.st p.pid e y.d y.m y.st :=
    ⟨⟨after h.m fr,keyAfter h.id fr,h.ms,by omega,adr.m u one⟩,
     keyAfter h.d.info.address fr,after h.st fr,h.ss,by omega,adr.st u one⟩
  refine combine (b := 200) (ObserveMarket.checked m 6004) ?_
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
  exact FundAccounts.checked ⟨after h.f g,after h.x g,keyAfter h.id g,keyAfter h.m.info.address g,
    h.fs,h.xs,by omega,adr.fx u one v two w three⟩

end Program.FundSampleAdmission
