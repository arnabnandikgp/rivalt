import RegisterResidualRoute

namespace Program.RegisterResidualEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateBank RegisterResidual RegisterResidualRoute RegisterFrame

def EmptyBalance (bs : Bytes) :=
  Wire.read bs 74 2 = 0 ∧ Wire.read bs 76 16 = 0 ∧ Wire.read bs 92 8 = 0

theorem empty (d : Key) (owner : Bytes) (b : UInt8) (len : owner.length = 32) :
    EmptyBalance (RegisterResidual.record d owner b) := by
  have tail : (RegisterResidual.record d owner b).drop 74 = Creation.zeros 26 := by
    rw [RegisterResidual.record,← List.append_assoc,List.drop_left' (by simp [asBytes,width,len])]
  have next (n : Nat) : (RegisterResidual.record d owner b).drop (74+n) =
      (Creation.zeros 26).drop n := by rw [← List.drop_drop,tail]
  unfold EmptyBalance Wire.read
  rw [tail,next 2,next 18]
  decide

structure View (w : SvmState) (g dom ma dst pid : Ptr) (e : Env) (d m : Raw) : Prop where
  user : RegisterGuard.User w ma pid e m
  domain : Address.Stored w (AccountView.keyPtr dom) d.account.key
  layout : Layout w g dst
  left : (AccountView.keyPtr dom).toNat+32 ≤ (AccountView.dataPtr dst).toNat
  right : (AccountView.dataPtr ma+42).toNat+32 ≤ (AccountView.dataPtr dst).toNat

theorem complete {w u : SvmState} {g dom ma dst pid : Ptr} {e : Env} {d m : Raw}
    (h : View w g dom ma dst pid e d m)
    (zero : BytesAt w (AccountView.dataPtr dst) (Creation.zeros 100))
    (ok : guards dom ma pid w = .ok () u) (b : UInt8) :
    ∃ post, save dom ma dst b u = .ok () post ∧ Saved w post g dst
      (RegisterResidual.record d.account.key (field m 42 32) b) ∧
      EmptyBalance (RegisterResidual.record d.account.key (field m 42 32) b) := by
  have frame := (checked (d := d) h.user h.domain).frame _ ok
  have above := h.layout.dst
  have right := h.layout.right
  have initial := OwnerScratch.keepInput zero (by omega) (GovernInput.below frame)
  have key := (GovernInput.keyAfter h.domain frame).bytes
  obtain ⟨owner,len⟩ := RegisterWrite.slice (GovernInput.after h.user.info frame).bytes 42 32
    (by rw [h.user.size];decide) (by decide)
  obtain ⟨post,op,last⟩ := written (x := d.account.key) initial key owner len (.inr h.left) (.inr h.right) b
  have first : Updated w w (AccountView.dataPtr dst) (Creation.zeros 100) :=
    ⟨zero,fun _ _ => rfl,rfl⟩
  refine ⟨post,op,settled h.layout rfl first frame last ?_,empty _ _ _ len⟩
  simp [Creation.zeros,RegisterResidual.record,asBytes,width,len]

abbrev Open (s t w : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (b : UInt8) (size : Ptr := 8) :=
  CreateSingle.Opened s (args t (domainPtr i xs) (margin i xs)) w (payer i xs) (dst i xs)
    (system i xs) (OwnerPair.program i xs size) (buf t) 4 100 b

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o d m a y : Raw) (size : Ptr := 8) : Prop where
  serialized : ValidSerializedInput s i xs size
  count : xs.length = 5
  bytes : BytesAt s (OwnerPair.message i xs) ix
  fresh : CreateFresh.Linked s (payer i xs) (dst i xs) (system i xs) o a y 0
  cfg : CreateMargin.View s (domainPtr i xs) (OwnerPair.program i xs size) e d
  info : GovernInput.Image s (margin i xs) m
  len : m.data.length = 1698
  mapping : ∀ t, before (domainPtr i xs) (margin i xs) (OwnerPair.program i xs size) s = .ok () t →
    CreateSingle.Mapping s (args t (domainPtr i xs) (margin i xs)) (payer i xs) (dst i xs)
      (system i xs) (OwnerPair.program i xs size) (buf t) 4 100 e o a y (seeds d m)
  inputs : ∀ t b w, before (domainPtr i xs) (margin i xs) (OwnerPair.program i xs size) s = .ok () t → Open s t w i xs b size →
    View w (payer i xs) (domainPtr i xs) (margin i xs) (dst i xs) (OwnerPair.program i xs size) e d m

def Allowed (s : SvmState) (g : Ptr) (e : Env) (hash : Registry.Digest) (o d m a y : Raw) :=
  cost s 100 ≤ funds s g ∧ ∃ out, Registry.dispatch e hash ix [o,d,m,a,y] = some ([o,d,m,out,y],[])

def Effects (s post : SvmState) (g dst pid : Ptr) (e : Env) (hash : Registry.Digest) (o d m a y : Raw) :=
  cost s 100 ≤ funds s g ∧ funds post g = funds s g - cost s 100 ∧
  funds post dst = cost s 100 ∧ funds post g + funds post dst = funds s g ∧
  ∃ w out, Registry.dispatch e hash ix [o,d,m,a,y] = some ([o,d,m,out,y],[]) ∧
    Allocated w g dst pid 100 o.account.key e.runtime.clearing (funds s g) (cost s 100) ∧
    Saved w post g dst out.data ∧ EmptyBalance out.data

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {e : Env} {o d m a y : Raw}

theorem committedAt {size : Ptr} (link : Linked s i xs e o d m a y size) (hash : Registry.Digest) {post : SvmState}
    (ok : Register.residual (payer i xs) (domainPtr i xs) (margin i xs)
      (dst i xs) (system i xs) (OwnerPair.program i xs size) s = .ok () post) :
    Effects s post (payer i xs) (dst i xs) (OwnerPair.program i xs size) e hash o d m a y := by
  rw [RegisterResidualRoute.run link.fresh] at ok
  obtain ⟨t,b,w,u,auth,op,check,last⟩ := ok
  have cfg := (RegisterResidualRoute.domain link.cfg link.info link.len).iff.mp ⟨t,auth⟩
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := CreateSingle.allocation (link.mapping t auth) op
  have h := link.inputs t b w auth op
  have valid := (checked (d := d) h.user h.domain).iff.mp ⟨u,check⟩
  obtain ⟨out,step,saved,empty⟩ := complete h alloc.zero check b
  rw [last] at step
  cases step
  have g := saved.payer.trans alloc.debit
  have credit := saved.dest.trans alloc.credit
  exact ⟨paid,g,credit,by rw [g,credit,Nat.sub_add_cancel paid],w,initialized e d m a b,
    (host ..).mpr ⟨ready,cfg,valid,b,addr,rfl⟩,alloc,saved,empty⟩

theorem acceptedAt {size : Ptr} (link : Linked s i xs e o d m a y size) (hash : Registry.Digest) :
    (∃ post, Register.residual (payer i xs) (domainPtr i xs) (margin i xs)
      (dst i xs) (system i xs) (OwnerPair.program i xs size) s = .ok () post) ↔ Allowed s (payer i xs) e hash o d m a y := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,out,call,_⟩ := committedAt link hash ok
    exact ⟨paid,out,call⟩
  · rintro ⟨paid,out,call⟩
    obtain ⟨ready,cfg,valid,b,addr,_⟩ := (host ..).mp call
    obtain ⟨t,auth⟩ := (RegisterResidualRoute.domain link.cfg link.info link.len).iff.mpr cfg
    have mapping := link.mapping t auth
    obtain ⟨w,op⟩ := (CreateSingle.admissible (b := b) mapping).mpr ⟨ready,addr,paid⟩
    have alloc := (CreateSingle.allocation mapping op).2
    have h := link.inputs t b w auth op
    obtain ⟨u,check⟩ := (checked (d := d) h.user h.domain).iff.mpr valid
    obtain ⟨post,last,_⟩ := complete h alloc.zero check b
    refine ⟨post,?_⟩
    rw [RegisterResidualRoute.run link.fresh]
    exact ⟨t,b,w,u,auth,op,check,last⟩

theorem committed (link : Linked s i xs e o d m a y) (hash : Registry.Digest) {post : SvmState}
    (ok : Register.entry i s = .ok () post) :
    Effects s post (payer i xs) (dst i xs) (program i xs) e hash o d m a y := by
  rw [route link.serialized link.count link.bytes] at ok
  exact committedAt link hash ok

theorem accepted (link : Linked s i xs e o d m a y) (hash : Registry.Digest) :
    (∃ post, Register.entry i s = .ok () post) ↔ Allowed s (payer i xs) e hash o d m a y := by
  rw [route link.serialized link.count link.bytes]
  exact acceptedAt link hash

def Receipt (s : SvmState) (g dst pid : Ptr) (e : Env) (hash : Registry.Digest)
    (o d m a y : Raw) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s g e hash o d m a y ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post g dst pid e hash o d m a y

theorem receipt (link : Linked s i xs e o d m a y) (hash : Registry.Digest) :
    Receipt s (payer i xs) (dst i xs) (program i xs) e hash o d m a y (Register.entry i s) := by
  cases step : Register.entry i s with
  | ok v post => cases v;exact committed link hash step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link hash).mpr h
    rw [step] at ok
    contradiction

end Program.RegisterResidualEntry
