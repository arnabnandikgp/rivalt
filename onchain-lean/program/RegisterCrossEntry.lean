import RegisterFrame

namespace Program.RegisterCrossEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateBank RegisterExec RegisterCross RegisterFrame

structure View (t : SvmState) (g p d pid : Ptr) (e : Env) (m : Raw) : Prop where
  user : RegisterGuard.User t p pid e m
  layout : Layout t g d
  apart : (AccountView.dataPtr p+10).toNat+32 ≤ (AccountView.dataPtr d).toNat

theorem complete {w t u : SvmState} {g p d pid : Ptr} {e : Env} {m : Raw} {b : UInt8}
    (h : View t g p d pid e m) (level : t.stackSp = w.stackSp)
    (im : Updated w t (AccountView.dataPtr d) (base m.account.key b))
    (ok : guards p pid t = .ok () u) :
    ∃ post, finish p d u = .ok () post ∧ Saved w post g d (data m b) := by
  have frame := (checked h.user).frame _ ok
  have above := h.layout.dst
  have right := h.layout.right
  have initial := OwnerScratch.keepInput im.data (by omega) (GovernInput.below frame)
  obtain ⟨source,len⟩ := RegisterWrite.slice (GovernInput.after h.user.info frame).bytes
    10 32 (by rw [h.user.size];decide) (by decide)
  obtain ⟨post,op,last⟩ := RegisterWrite.crossWrite initial source len (.inr h.apart)
  refine ⟨post,op,settled h.layout level im frame last ?_⟩
  simp [base,RegisterExec.record,Creation.zeros,width,len]

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o m a y : Raw) (size : Ptr := 8) : Prop where
  serialized : ValidSerializedInput s i xs size
  count : xs.length = 4
  bytes : BytesAt s (OwnerPair.message i xs) ix
  mapping : CreateSingle.Mapping s (args s (margin i xs)) (payer i xs) (dst i xs) (system i xs)
    (OwnerPair.program i xs size) (buf s) 2 124 e o a y (seeds m)
  key : ∀ b w, Open s w (payer i xs) (margin i xs) (dst i xs) (system i xs) (OwnerPair.program i xs size) b →
    BytesAt w (AccountView.keyPtr (margin i xs)) (asBytes m.account.key)
  apart : (AccountView.keyPtr (margin i xs)).toNat+32 ≤ (AccountView.dataPtr (dst i xs)).toNat
  inputs : ∀ b w t, Open s w (payer i xs) (margin i xs) (dst i xs) (system i xs) (OwnerPair.program i xs size) b →
    save (margin i xs) (dst i xs) b w = .ok () t →
    View t (payer i xs) (margin i xs) (dst i xs) (OwnerPair.program i xs size) e m

def Allowed (s : SvmState) (g : Ptr) (e : Env) (hash : Registry.Digest) (o m a y : Raw) :=
  cost s 124 ≤ funds s g ∧ ∃ out, Registry.dispatch e hash ix [o,m,a,y] = some ([o,m,out,y],[])

def Effects (s post : SvmState) (g d pid : Ptr) (e : Env) (hash : Registry.Digest) (o m a y : Raw) :=
  cost s 124 ≤ funds s g ∧ funds post g = funds s g - cost s 124 ∧
  funds post d = cost s 124 ∧ funds post g + funds post d = funds s g ∧
  (∀ j, j < Wire.read m.data 150 4 → Wire.read m.data (158+96*j) 8 = 0) ∧
  ∃ w out, Registry.dispatch e hash ix [o,m,a,y] = some ([o,m,out,y],[]) ∧
    Allocated w g d pid 124 o.account.key e.runtime.clearing (funds s g) (cost s 124) ∧
    Saved w post g d out.data

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {e : Env} {o m a y : Raw}

theorem committedAt {size : Ptr} (link : Linked s i xs e o m a y size) (hash : Registry.Digest) {post : SvmState}
    (ok : Register.cross (payer i xs) (margin i xs)
      (dst i xs) (system i xs) (OwnerPair.program i xs size) s = .ok () post) :
    Effects s post (payer i xs) (dst i xs) (OwnerPair.program i xs size) e hash o m a y := by
  rw [RegisterCross.run link.mapping.input] at ok
  obtain ⟨b,w,t,u,op,saveOk,guardOk,last⟩ := ok
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := CreateSingle.allocation link.mapping op
  obtain ⟨r,first,hdr,level⟩ := initial (e := e) (o := o) (m := m) alloc
    (link.key b w op) link.apart b
  rw [saveOk] at first
  cases first
  have h := link.inputs b w t op saveOk
  have good := (checked h.user).iff.mp ⟨u,guardOk⟩
  obtain ⟨out,step,saved⟩ := complete h level hdr guardOk
  rw [last] at step
  cases step
  have g := saved.payer.trans alloc.debit
  have d := saved.dest.trans alloc.credit
  exact ⟨paid,g,d,by rw [g,d,Nat.sub_add_cancel paid],(Registry.flat_iff m).mp good.2.2,
    w,initialized e m a b,(host ..).mpr ⟨ready,good,b,addr,rfl⟩,alloc,saved⟩

theorem acceptedAt {size : Ptr} (link : Linked s i xs e o m a y size) (hash : Registry.Digest) :
    (∃ post, Register.cross (payer i xs) (margin i xs)
      (dst i xs) (system i xs) (OwnerPair.program i xs size) s = .ok () post) ↔ Allowed s (payer i xs) e hash o m a y := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,_,out,call,_⟩ := committedAt link hash ok
    exact ⟨paid,out,call⟩
  · rintro ⟨paid,out,call⟩
    obtain ⟨ready,good,b,addr,_⟩ := (host ..).mp call
    obtain ⟨w,op⟩ := (CreateSingle.admissible (b := b) link.mapping).mpr ⟨ready,addr,paid⟩
    have alloc := (CreateSingle.allocation link.mapping op).2
    obtain ⟨t,first,hdr,level⟩ := initial (e := e) (o := o) (m := m) alloc
      (link.key b w op) link.apart b
    have h := link.inputs b w t op first
    obtain ⟨u,ok⟩ := (checked h.user).iff.mpr good
    obtain ⟨post,last,_⟩ := complete h level hdr ok
    refine ⟨post,?_⟩
    rw [RegisterCross.run link.mapping.input]
    exact ⟨b,w,t,u,op,first,ok,last⟩

theorem committed (link : Linked s i xs e o m a y) (hash : Registry.Digest) {post : SvmState}
    (ok : Register.entry i s = .ok () post) :
    Effects s post (payer i xs) (dst i xs) (program i xs) e hash o m a y := by
  rw [route link.serialized link.count link.bytes] at ok
  exact committedAt link hash ok

theorem accepted (link : Linked s i xs e o m a y) (hash : Registry.Digest) :
    (∃ post, Register.entry i s = .ok () post) ↔ Allowed s (payer i xs) e hash o m a y := by
  rw [route link.serialized link.count link.bytes]
  exact acceptedAt link hash

def Receipt (s : SvmState) (g d pid : Ptr) (e : Env) (hash : Registry.Digest)
    (o m a y : Raw) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s g e hash o m a y ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post g d pid e hash o m a y

theorem receipt (link : Linked s i xs e o m a y) (hash : Registry.Digest) :
    Receipt s (payer i xs) (dst i xs) (program i xs) e hash o m a y (Register.entry i s) := by
  cases step : Register.entry i s with
  | ok v post => cases v;exact committed link hash step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link hash).mpr h
    rw [step] at ok
    contradiction

end Program.RegisterCrossEntry
