import ObserveFundRoute

namespace Program.ObserveFundEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveTerms ObserveFundBank ObserveFundRoute ObserveFundHost CreateBank

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (x : Slots) (n : UInt64)
    (e : Env) (o c d m st a f acc y : Raw) (ix : Bytes) : Prop where
  serialized : ValidSerializedInput s i xs (s.readU64 (afterAccsPtr i xs))
  wide : (33+4*n) ≤ (s.readU64 (afterAccsPtr i xs))
  count : xs.length = 9
  eq : slots i xs (s.readU64 (afterAccsPtr i xs)) = x
  form : Form ix n
  bytes : BytesAt s (OwnerPair.message i xs) ix
  admin : ObserveAccess.Admin s x.g x.p x.d x.m x.st x.pid e o c d m st
  above : s.stackSp.toNat ≤ (x.g+ABI.accLamportsOffset).toNat
  room : (x.g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.f).toNat
  schedule : ∀ t, auth x s = .ok () t → t.rent = s.rent
  bank : ∀ t, auth x s = .ok () t → Context t x e o m f acc y
  risk : ∀ t u, auth x s = .ok () t → Both t u x → ObserveAccess.Risk u x.d x.m x.a x.pid e d m a
  inputs : ∀ t u, auth x s = .ok () t → Both t u x → ObserveFundFinish.Readback u x n e st ix

def Allowed (s : SvmState) (x : Slots) (e : Env) (oracle : Key) (lookup : Derive)
    (o c d m st a f acc y : Raw) (ix : Bytes) :=
  costBoth s ≤ funds s x.g ∧ ∃ r z v, Observation.dispatch e oracle lookup ix [o,c,d,m,st,a,f,acc,y] =
    some ([o,c,d,m,st,r,z,v,y],[])

def Effects (s post : SvmState) (x : Slots) (n : UInt64) (e : Env) (oracle : Key) (lookup : Derive)
    (o c d m st a f acc y : Raw) (ix : Bytes) :=
  costBoth s ≤ funds s x.g ∧ funds post x.g = funds s x.g - costBoth s ∧
  funds post x.f = cost s 283 ∧ funds post x.acc = cost s 150 ∧
  funds post x.g + funds post x.f + funds post x.acc = funds s x.g ∧
  eligible e st a ix n ∧ e.clock.time.toNat < deadline e ix ∧
  ∃ t u b k r z v, Observation.dispatch e oracle lookup ix [o,c,d,m,st,a,f,acc,y] =
      some ([o,c,d,m,st,r,z,v,y],[]) ∧
    auth x s = .ok () t ∧ Paid t u x e o m f acc y b k ∧
    ObserveFundFinish.Saved u post x r.data z.data v.data

variable {s : SvmState} {i n : Ptr} {xs : List SerializedAccSpec} {x : Slots}
    {e : Env} {o c d m st a f acc y : Raw} {ix : Bytes}

theorem payer (link : Linked s i xs x n e o c d m st a f acc y ix) {t : SvmState}
    (ok : auth x s = .ok () t) : funds t x.g = funds s x.g := by
  have frame := (ObserveAccess.authorized link.admin 6007).frame _ ok
  exact CreateGrantClock.balance (GovernInput.below frame) link.above
    (Nat.le_trans link.room (Nat.le_of_lt (UInt64.toNat_lt _)))

theorem committed (link : Linked s i xs x n e o c d m st a f acc y ix) (oracle : Key) (lookup : Derive)
    {post : SvmState} (ok : ObserveSetup.entry i s = .ok () post) :
    Effects s post x n e oracle lookup o c d m st a f acc y ix := by
  rw [route link.serialized link.wide link.count link.form link.bytes,link.eq,ObserveFundRoute.run] at ok
  obtain ⟨t,u,v,auth,bank,check,last⟩ := ok
  have admin := (ObserveAccess.authorized link.admin 6007).iff.mp ⟨_,auth⟩
  obtain ⟨b,k,alloc⟩ := paid (link.bank t auth) bank
  obtain ⟨budget,rf,kf,rx,kx⟩ := alloc.allowed
  have r := link.risk t u auth bank
  have rule := ObserveAccess.snapshot r
  have vars := rule.iff.mp ⟨v,check⟩
  have result := ObserveFundFinish.complete (link.inputs t u auth bank) (rule.frame v check)
    r.account r.len alloc.terms alloc.state
  have good := result.1 post last
  obtain ⟨z,step,out⟩ := result.2 good
  rw [step] at last
  cases last
  have debit := out.payer.trans alloc.debit
  have left := out.first.trans alloc.left
  have right := out.second.trans alloc.right
  have total := alloc.conserved
  rw [← out.payer,← out.first,← out.second,payer link auth] at total
  unfold costBoth cost at budget debit
  unfold cost at left right
  rw [link.schedule t auth,payer link auth] at budget debit
  rw [link.schedule t auth] at left right
  have pos : 0 < (period ix).toNat := by rw [duration];split <;> decide
  have future := (Observation.boundary e.clock.time.toNat _ pos).1
  exact ⟨budget,debit,left,right,total,good,future,t,u,b,k,change a e ix,
    initialized e f (data m b ix n),initialized e acc (ObserveFundRecord.record m k true),
    (host link.form ..).mpr ⟨b,k,⟨admin,rf,kf,rx,kx,vars,good⟩,rfl,rfl,rfl⟩,auth,alloc,out⟩

theorem accepted (link : Linked s i xs x n e o c d m st a f acc y ix) (oracle : Key) (lookup : Derive) :
    (∃ post, ObserveSetup.entry i s = .ok () post) ↔ Allowed s x e oracle lookup o c d m st a f acc y ix := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨budget,_,_,_,_,_,_,_,_,_,_,r,z,v,step,_⟩ := committed link oracle lookup ok
    exact ⟨budget,r,z,v,step⟩
  · rintro ⟨budget,r,z,v,step⟩
    obtain ⟨b,k,⟨admin,rf,kf,rx,kx,vars,good⟩,_⟩ := (host link.form ..).mp step
    obtain ⟨t,auth⟩ := (ObserveAccess.authorized link.admin 6007).iff.mpr admin
    have enough : costBoth t ≤ funds t x.g := by
      unfold costBoth cost
      rw [link.schedule t auth,payer link auth]
      exact budget
    have ctx := link.bank t auth
    obtain ⟨u,bank⟩ := funded (b := b) (k := k) ctx ⟨enough,rf,kf,rx,kx⟩
    obtain ⟨_,_,alloc⟩ := paid ctx bank
    have risk := link.risk t u auth bank
    have rule := ObserveAccess.snapshot risk
    obtain ⟨w,check⟩ := rule.iff.mpr vars
    have result := ObserveFundFinish.complete (link.inputs t u auth bank) (rule.frame w check)
      risk.account risk.len alloc.terms alloc.state
    obtain ⟨post,last,_⟩ := result.2 good
    refine ⟨post,?_⟩
    rw [route link.serialized link.wide link.count link.form link.bytes,link.eq,ObserveFundRoute.run]
    exact ⟨t,u,w,auth,bank,check,last⟩

def Receipt (s : SvmState) (x : Slots) (n : UInt64) (e : Env) (oracle : Key) (lookup : Derive)
    (o c d m st a f acc y : Raw) (ix : Bytes) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s x e oracle lookup o c d m st a f acc y ix ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post x n e oracle lookup o c d m st a f acc y ix

theorem receipt (link : Linked s i xs x n e o c d m st a f acc y ix) (oracle : Key) (lookup : Derive) :
    Receipt s x n e oracle lookup o c d m st a f acc y ix (ObserveSetup.entry i s) := by
  cases step : ObserveSetup.entry i s with
  | ok v post => cases v;exact committed link oracle lookup step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link oracle lookup).mpr h
    rw [step] at ok
    contradiction

end Program.ObserveFundEntry
