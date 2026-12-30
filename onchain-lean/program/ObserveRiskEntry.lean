import ObserveRiskFinish

namespace Program.ObserveRiskEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveRisk ObserveRiskRoute ObserveRiskFinish CreateBank CreateSingle

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (x : Slots)
    (e : Env) (o c d m st a y : Raw) (cap : UInt16) : Prop where
  serialized : ValidSerializedInput s i xs (s.readU64 (afterAccsPtr i xs))
  wide : 10 ≤ (s.readU64 (afterAccsPtr i xs))
  count : xs.length = 7
  eq : slots i xs (s.readU64 (afterAccsPtr i xs)) = x
  bytes : BytesAt s (OwnerPair.message i xs) (ix cap)
  above : s.stackSp.toNat ≤ (OwnerPair.message i xs).toNat
  admin : ObserveAccess.Admin s x.g x.p x.d x.m x.st x.pid e o c d m st
  payer : s.stackSp.toNat ≤ (x.g+ABI.accLamportsOffset).toNat
  room : (x.g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.dst).toNat
  schedule : ∀ t, auth x s = .ok () t → t.rent = s.rent
  mapping : ∀ t, auth x s = .ok () t →
    Mapping t (args x t) x.g x.dst x.sys x.pid (buf t) 3 243 e o a y (seeds d m)
  reads : ∀ t b w, auth x s = .ok () t → opened t w x b → Readback w x e d m st

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {x : Slots}
    {e : Env} {o c d m st a y : Raw} {cap : UInt16}

theorem payer (link : Linked s i xs x e o c d m st a y cap) {t : SvmState}
    (ok : auth x s = .ok () t) : funds t x.g = funds s x.g := by
  have frame := (ObserveAccess.authorized link.admin 6004).frame _ ok
  exact CreateGrantClock.balance (GovernInput.below frame) link.payer
    (Nat.le_trans link.room (Nat.le_of_lt (UInt64.toNat_lt _)))

theorem parsed (link : Linked s i xs x e o c d m st a y cap) (post : SvmState) :
    ObserveSetup.entry i s = .ok () post ↔ ∃ t b w, auth x s = .ok () t ∧
      opened t w x b ∧ finish x cap b w = .ok () post := by
  have step (t : SvmState) (ok : auth x s = .ok () t) :
      (loadU16 x.msg 8 >>= issue x) t = .ok () post ↔
      ∃ b w, opened t w x b ∧ finish x cap b w = .ok () post := by
    have frame := (ObserveAccess.authorized link.admin 6004).frame _ ok
    have kept := OwnerScratch.keepInput link.bytes link.above (GovernInput.below frame)
    have size : (ix cap).length = 10 := by simp [ix,tag,width]
    have arg := OwnerRead.read16 kept 8 (by omega)
    have eq : ((ix cap).drop 8).take 2 = encode 2 cap.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ cap.toNat_lt] at arg
    have word : t.readU16 (x.msg+8) = cap := by
      rw [← link.eq]
      exact UInt16.toNat_inj.mp arg
    simp only [Bind.bind,SolanaM.bind,loadU16,rawLoadU16,word]
    exact run (link.mapping t ok).input cap post
  rw [route link.serialized link.wide link.count cap link.bytes,link.eq,execute,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨t,ok,z⟩
    obtain ⟨b,w,h⟩ := (step _ ok).mp z
    exact ⟨t,b,w,ok,h⟩
  · rintro ⟨t,b,w,ok,h⟩
    exact ⟨t,ok,(step _ ok).mpr ⟨b,w,h⟩⟩

theorem sizes (link : Linked s i xs x e o c d m st a y cap) {t : SvmState}
    (ok : auth x s = .ok () t) :
    m.data.length = 83 ∧ st.data.length = 51 := by
  obtain ⟨⟨⟩,u,one,_⟩ := (bind_ok_iff ..).mp ok
  have view := link.admin.market u one
  exact ⟨view.market.size,view.size⟩

def Allowed (s : SvmState) (x : Slots) (e : Env) (oracle : Key) (lookup : Derive)
    (o c d m st a y : Raw) (cap : UInt16) :=
  cost s 243 ≤ funds s x.g ∧ ∃ out, Observation.dispatch e oracle lookup (ix cap) [o,c,d,m,st,a,y] =
    some ([o,c,d,m,st,out,y],[])

def Effects (s post : SvmState) (x : Slots) (e : Env) (oracle : Key) (lookup : Derive)
    (o c d m st a y : Raw) (cap : UInt16) :=
  cost s 243 ≤ funds s x.g ∧ funds post x.g = funds s x.g - cost s 243 ∧
  funds post x.dst = cost s 243 ∧ funds post x.g + funds post x.dst = funds s x.g ∧
  eligible e m st cap ∧ e.clock.time.toNat < deadline e ∧ deadline e ≤ e.clock.time.toNat+3600 ∧
  ∃ w out, Observation.dispatch e oracle lookup (ix cap) [o,c,d,m,st,a,y] =
      some ([o,c,d,m,st,out,y],[]) ∧
    Allocated w x.g x.dst x.pid 243 o.account.key e.runtime.clearing (funds s x.g) (cost s 243) ∧
    Saved w post x out.data

theorem committed (link : Linked s i xs x e o c d m st a y cap) (oracle : Key) (lookup : Derive)
    {post : SvmState} (ok : ObserveSetup.entry i s = .ok () post) :
    Effects s post x e oracle lookup o c d m st a y cap := by
  obtain ⟨t,b,w,auth,op,last⟩ := (parsed link post).mp ok
  have cfg := (ObserveAccess.authorized link.admin 6004).iff.mp ⟨_,auth⟩
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := allocation (link.mapping t auth) op
  unfold cost at paid alloc
  rw [payer link auth,link.schedule t auth] at paid alloc
  obtain ⟨ms,ss⟩ := sizes link auth
  have done := finished (link.reads t b w auth op) ms ss alloc.zero cap b
  have good := done.1 post last
  obtain ⟨z,step,saved⟩ := done.2 good
  rw [step] at last
  cases last
  have debit := saved.payer.trans alloc.debit
  have credit := saved.credit.trans alloc.credit
  have window := Observation.boundary e.clock.time.toNat 3600 (by decide)
  exact ⟨paid,debit,credit,by rw [debit,credit,Nat.sub_add_cancel paid],good,window.1,window.2.1,
    w,initialized e d m st a cap b,(host ..).mpr ⟨cfg,ready,good,b,addr,rfl⟩,alloc,saved⟩

theorem accepted (link : Linked s i xs x e o c d m st a y cap) (oracle : Key) (lookup : Derive) :
    (∃ post, ObserveSetup.entry i s = .ok () post) ↔ Allowed s x e oracle lookup o c d m st a y cap := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,_,_,_,out,step,_⟩ := committed link oracle lookup ok
    exact ⟨paid,out,step⟩
  · rintro ⟨paid,out,step⟩
    obtain ⟨cfg,ready,good,b,addr,_⟩ := (host ..).mp step
    obtain ⟨t,auth⟩ := (ObserveAccess.authorized link.admin 6004).iff.mpr cfg
    have map := link.mapping t auth
    have enough : cost t 243 ≤ funds t x.g := by
      rw [payer link auth,cost,link.schedule t auth]
      exact paid
    obtain ⟨w,op⟩ := (admissible (b := b) map).mpr ⟨ready,addr,enough⟩
    have alloc := (allocation map op).2
    obtain ⟨ms,ss⟩ := sizes link auth
    obtain ⟨post,last,_⟩ := (finished (link.reads t b w auth op) ms ss alloc.zero cap b).2 good
    exact ⟨post,(parsed link _).mpr ⟨t,b,w,auth,op,last⟩⟩

def Receipt (s : SvmState) (x : Slots) (e : Env) (oracle : Key) (lookup : Derive)
    (o c d m st a y : Raw) (cap : UInt16) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s x e oracle lookup o c d m st a y cap ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post x e oracle lookup o c d m st a y cap

theorem receipt (link : Linked s i xs x e o c d m st a y cap) (oracle : Key) (lookup : Derive) :
    Receipt s x e oracle lookup o c d m st a y cap (ObserveSetup.entry i s) := by
  cases step : ObserveSetup.entry i s with
  | ok v post => cases v;exact committed link oracle lookup step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link oracle lookup).mpr h
    rw [step] at ok
    contradiction

end Program.ObserveRiskEntry
