import RegisterPositionPlace

namespace Program.RegisterPositionEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage CreateBank RegisterExec RegisterPosition RegisterFrame RegisterPositionPlace

theorem readback (a p : Raw) (b : UInt8) (len : a.data.length = 64) :
    Wire.read (data a p b) 79 2 = (chosen a p).toNat ∧ Wire.read (data a p b) 108 8 = 1 := by
  have pre : (prefixBytes p.account.key b ++ field a 10 32 ++ [0] ++ field a 42 4).length = 79 := by
    simp [prefixBytes,asBytes,width,field,len]
  have tail : (data a p b).drop 79 = encode 2 (chosen a p).toNat ++
      (Creation.zeros 27 ++ (encode 8 1 ++ Creation.zeros 8)) := by
    rw [data,RegisterExec.record,List.append_assoc,List.append_assoc,List.append_assoc,List.drop_left' pre]
  unfold Wire.read
  rw [show 108 = 79+29 by rfl,← List.drop_drop,tail,List.take_left' (width 2 _),
    roundTrip 2 _ (chosen a p).toNat_lt]
  rw [show 29 = 2+27 by rfl,← List.drop_drop,List.drop_left' (width 2 _)]
  exact ⟨rfl,by decide⟩

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (o l m p a y : Raw) (size : Ptr := 8) : Prop where
  serialized : ValidSerializedInput s i xs size
  count : xs.length = 6
  bytes : BytesAt s (OwnerPair.message i xs) ix
  mapping : CreateSingle.Mapping s (args s (ip i xs)) (payer i xs) (dst i xs) (system i xs)
    (OwnerPair.program i xs size) (buf s) 2 124 e o a y (seeds p)
  key : ∀ b w, Open s w (payer i xs) (ip i xs) (dst i xs) (system i xs) (OwnerPair.program i xs size) b →
    BytesAt w (AccountView.keyPtr (ip i xs)) (asBytes p.account.key)
  apart : (AccountView.keyPtr (ip i xs)).toNat+32 ≤ (AccountView.dataPtr (dst i xs)).toNat
  inputs : ∀ b w t, Open s w (payer i xs) (ip i xs) (dst i xs) (system i xs) (OwnerPair.program i xs size) b →
    save (ip i xs) (dst i xs) b w = .ok () t →
    Context t (payer i xs) (layout i xs) (margin i xs) (ip i xs) (dst i xs) (OwnerPair.program i xs size) e l m p

def Allowed (s : SvmState) (g : Ptr) (e : Env) (hash : Registry.Digest) (o l m p a y : Raw) :=
  cost s 124 ≤ funds s g ∧ ∃ out, Registry.dispatch e hash ix [o,l,m,p,a,y] = some ([o,l,m,p,out,y],[])

def Effects (s post : SvmState) (g d pid : Ptr) (e : Env) (hash : Registry.Digest) (o l m p a y : Raw) :=
  cost s 124 ≤ funds s g ∧ funds post g = funds s g - cost s 124 ∧
  funds post d = cost s 124 ∧ funds post g + funds post d = funds s g ∧
  Wire.read p.data 57 8 = 0 ∧ (chosen l p).toNat < count l ∧
  ∃ w out, Registry.dispatch e hash ix [o,l,m,p,a,y] = some ([o,l,m,p,out,y],[]) ∧
    Allocated w g d pid 124 o.account.key e.runtime.clearing (funds s g) (cost s 124) ∧
    Saved w post g d out.data ∧ Wire.read out.data 79 2 = (chosen l p).toNat ∧
    Wire.read out.data 108 8 = 1

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {e : Env} {o l m p a y : Raw}

theorem committedAt {size : Ptr} (link : Linked s i xs e o l m p a y size) (hash : Registry.Digest)
    (bind : agrees hash l p) {post : SvmState}
    (ok : Register.position (payer i xs) (layout i xs) (margin i xs) (ip i xs)
      (dst i xs) (system i xs) (OwnerPair.program i xs size) s = .ok () post) :
    Effects s post (payer i xs) (dst i xs) (OwnerPair.program i xs size) e hash o l m p a y := by
  rw [RegisterPosition.run link.mapping.input] at ok
  obtain ⟨b,w,t,u,op,saveOk,guardOk,last⟩ := ok
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := CreateSingle.allocation link.mapping op
  obtain ⟨r,first,hdr,level⟩ := initial (e := e) (o := o) (m := p) alloc
    (link.key b w op) link.apart b
  rw [saveOk] at first
  cases first
  have h := link.inputs b w t op saveOk
  have good := (RegisterPositionGuard.checked h.checks).iff.mp ⟨u,guardOk⟩
  obtain ⟨invalid,done⟩ := result h level hdr guardOk
  have valid : RegisterShard.valid (count l) := by
    apply Classical.byContradiction
    intro bad
    obtain ⟨v,failure⟩ := invalid bad
    rw [failure] at last
    contradiction
  obtain ⟨out,step,saved⟩ := done valid
  rw [last] at step
  cases step
  have g := saved.payer.trans alloc.debit
  have d := saved.dest.trans alloc.credit
  exact ⟨paid,g,d,by rw [g,d,Nat.sub_add_cancel paid],good.2.2.2.2.2.2.2,(range p valid).2,
    w,initialized e l p a b,(host _ _ _ _ _ _ _ _ _ bind).mpr ⟨ready,good,valid,b,addr,rfl⟩,
    alloc,saved,readback l p b h.checks.layout.size⟩

theorem acceptedAt {size : Ptr} (link : Linked s i xs e o l m p a y size) (hash : Registry.Digest)
    (bind : agrees hash l p) :
    (∃ post, Register.position (payer i xs) (layout i xs) (margin i xs) (ip i xs)
      (dst i xs) (system i xs) (OwnerPair.program i xs size) s = .ok () post) ↔ Allowed s (payer i xs) e hash o l m p a y := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,_,_,out,call,_⟩ := committedAt link hash bind ok
    exact ⟨paid,out,call⟩
  · rintro ⟨paid,out,call⟩
    obtain ⟨ready,good,valid,b,addr,_⟩ := (host _ _ _ _ _ _ _ _ _ bind).mp call
    obtain ⟨w,op⟩ := (CreateSingle.admissible (b := b) link.mapping).mpr ⟨ready,addr,paid⟩
    have alloc := (CreateSingle.allocation link.mapping op).2
    obtain ⟨t,first,hdr,level⟩ := initial (e := e) (o := o) (m := p) alloc
      (link.key b w op) link.apart b
    have h := link.inputs b w t op first
    obtain ⟨u,ok⟩ := (RegisterPositionGuard.checked h.checks).iff.mpr good
    obtain ⟨post,last,_⟩ := (result h level hdr ok).2 valid
    refine ⟨post,?_⟩
    rw [RegisterPosition.run link.mapping.input]
    exact ⟨b,w,t,u,op,first,ok,last⟩

theorem committed (link : Linked s i xs e o l m p a y) (hash : Registry.Digest)
    (bind : agrees hash l p) {post : SvmState}
    (ok : Register.entry i s = .ok () post) :
    Effects s post (payer i xs) (dst i xs) (program i xs) e hash o l m p a y := by
  rw [route link.serialized link.count link.bytes] at ok
  exact committedAt link hash bind ok

theorem accepted (link : Linked s i xs e o l m p a y) (hash : Registry.Digest)
    (bind : agrees hash l p) :
    (∃ post, Register.entry i s = .ok () post) ↔ Allowed s (payer i xs) e hash o l m p a y := by
  rw [route link.serialized link.count link.bytes]
  exact acceptedAt link hash bind

def Receipt (s : SvmState) (g d pid : Ptr) (e : Env) (hash : Registry.Digest)
    (o l m p a y : Raw) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s g e hash o l m p a y ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post g d pid e hash o l m p a y

theorem receipt (link : Linked s i xs e o l m p a y) (hash : Registry.Digest)
    (bind : agrees hash l p) :
    Receipt s (payer i xs) (dst i xs) (program i xs) e hash o l m p a y (Register.entry i s) := by
  cases step : Register.entry i s with
  | ok v post => cases v;exact committed link hash bind step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link hash bind).mpr h
    rw [step] at ok
    contradiction

end Program.RegisterPositionEntry
