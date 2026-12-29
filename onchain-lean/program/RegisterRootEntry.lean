import RegisterTree

namespace Program.RegisterRootEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateBank RegisterRoot RegisterTree

structure Readback (w : SvmState) (x : Slots) (a : Raw) (side : UInt8) (shard : UInt16) : Prop where
  layout : BytesAt w (AccountView.dataPtr x.src) a.data
  terms : BytesAt w (x.msg+8) (payload side shard)
  left : (AccountView.dataPtr x.src).toNat+64 ≤ (AccountView.dataPtr x.dst).toNat
  right : (AccountView.dataPtr x.dst).toNat+34 ≤ (x.msg+8).toNat

theorem finish {w : SvmState} {x : Slots} {a : Raw} {side : UInt8} {shard : UInt16}
    (h : Readback w x a side shard) (len : a.data.length = 64)
    (zero : BytesAt w (AccountView.dataPtr x.dst) (Creation.zeros 34)) (b : UInt8) :
    let action := (root x).finish (RegisterNode.header w x.dst b)
    (¬ valid a side shard → action = .err 6021 (RegisterNode.header w x.dst b)) ∧
    (valid a side shard → ∃ post, action = .ok () post ∧
      Updated w post (AccountView.dataPtr x.dst) (RegisterRoot.record (field a 42 4) side shard b)) := by
  have im := (CreateStore.init zero (by simp [Creation.zeros]) RegisterNode.tag b).2
  have lay := CreateStore.preserved im h.layout (.inr (by rw [len];exact h.left))
  have args := CreateStore.preserved im h.terms (.inl (by
    simp [width,Creation.zeros];exact h.right))
  have check := step lay len args
  simp only [root,RegisterNode.header,Bind.bind,SolanaM.bind,check]
  refine ⟨fun bad => ?_,fun good => ?_⟩
  · rw [ite_eq_right bad]
  rw [ite_eq_left good]
  obtain ⟨mid,size⟩ := RegisterWrite.slice h.layout 42 4 (by omega) (by decide)
  have before := h.left
  have limit := (AccountView.dataPtr x.dst).toNat_lt
  have pos : (AccountView.dataPtr x.src+42).toNat = (AccountView.dataPtr x.src).toNat+42 :=
    u64_add_ofNat_toNat_noWrap (k := 42) (by omega)
  exact written (l := AccountView.dataPtr x.src) zero mid size h.terms (.inr (by omega)) (.inl h.right) b

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (x : Slots) (e : Env)
    (o a d y : Raw) (side : UInt8) (shard : UInt16) (size : Ptr := 11) : Prop where
  serialized : ValidSerializedInput s i xs size
  count : xs.length = 4
  slotsEq : slots i xs size = x
  bytes : BytesAt s (OwnerPair.message i xs) (ix side shard)
  view : View s x (root x) e o d y (seeds a side shard)
  layout : RegisterGuard.Layout s x.src x.pid e a
  payer : (x.g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.dst).toNat
  header : (x.dst+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr x.dst).toNat
  inputs : ∀ t b w, (root x).check s = .ok () t → Open t w x (root x) b → Readback w x a side shard

def Allowed (s : SvmState) (x : Slots) (e : Env) (hash : Registry.Digest) (o a d y : Raw)
    (side : UInt8) (shard : UInt16) :=
  cost s 34 ≤ funds s x.g ∧
    ∃ out, Registry.dispatch e hash (ix side shard) [o,a,d,y] = some ([o,a,out,y],[])

def Empty (bs : Bytes) :=
  Wire.read bs 17 1 = 10 ∧ Wire.read bs 18 8 = 0 ∧ Wire.read bs 26 8 = 0

theorem initial (mid : Bytes) (side : UInt8) (shard : UInt16) (b : UInt8) (len : mid.length = 4) :
    Empty (RegisterRoot.record mid side shard b) := by
  have tail : (RegisterRoot.record mid side shard b).drop 17 = [10] ++ Creation.zeros 16 := by
    rw [RegisterRoot.record,← List.append_assoc,← List.append_assoc,← List.append_assoc,
      List.append_assoc _ [10],List.drop_left' (by simp [len,payload,width])]
  have after (n : Nat) : (RegisterRoot.record mid side shard b).drop (17+n) =
      ([10] ++ Creation.zeros 16).drop n := by rw [← List.drop_drop,tail]
  unfold Empty Wire.read
  rw [tail,after 1,after 9]
  decide

def Effects (s post : SvmState) (x : Slots) (e : Env) (hash : Registry.Digest) (o a d y : Raw)
    (side : UInt8) (shard : UInt16) :=
  cost s 34 ≤ funds s x.g ∧ funds post x.g = funds s x.g - cost s 34 ∧
  funds post x.dst = cost s 34 ∧ funds post x.g + funds post x.dst = funds s x.g ∧
  valid a side shard ∧
  ∃ w out, Registry.dispatch e hash (ix side shard) [o,a,d,y] = some ([o,a,out,y],[]) ∧
    Allocated w x.g x.dst x.pid 34 o.account.key e.runtime.clearing (funds s x.g) (cost s 34) ∧
    Updated w post (AccountView.dataPtr x.dst) out.data ∧ Empty out.data

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {x : Slots} {e : Env}
    {o a d y : Raw} {side : UInt8} {shard : UInt16}

theorem committedAt {size : Ptr} (link : Linked s i xs x e o a d y side shard size) (hash : Registry.Digest)
    {post : SvmState} (ok : RegisterTree.issue x (root x) s = .ok () post) :
    Effects s post x e hash o a d y side shard := by
  rw [RegisterTree.run link.view] at ok
  obtain ⟨ready,t,b,w,auth,op,last⟩ := ok
  have cfg := (RegisterGuard.layout link.layout).iff.mp ⟨t,auth⟩
  obtain ⟨addr,paid,alloc⟩ := RegisterNode.paid (link.view.mapping t auth) ready op
  obtain ⟨refuse,done⟩ := finish (link.inputs t b w auth op) link.layout.size alloc.zero b
  have good : valid a side shard := by
    apply Classical.byContradiction
    intro bad
    rw [refuse bad] at last
    contradiction
  obtain ⟨out,step,saved⟩ := done good
  rw [last] at step
  cases step
  have g := (CreateSettle.unchanged saved x.g link.payer).trans alloc.debit
  have credit := (CreateSettle.unchanged saved x.dst link.header).trans alloc.credit
  exact ⟨paid,g,credit,by rw [g,credit,Nat.sub_add_cancel paid],good,w,
    initialized e a d side shard b,(host ..).mpr ⟨ready,cfg,good,b,addr,rfl⟩,alloc,saved,
    initial _ _ _ _ (by simp [field,link.layout.size])⟩

theorem acceptedAt {size : Ptr} (link : Linked s i xs x e o a d y side shard size) (hash : Registry.Digest) :
    (∃ post, RegisterTree.issue x (root x) s = .ok () post) ↔ Allowed s x e hash o a d y side shard := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,_,out,call,_⟩ := committedAt link hash ok
    exact ⟨paid,out,call⟩
  · rintro ⟨paid,out,call⟩
    obtain ⟨ready,cfg,good,b,addr,_⟩ := (host ..).mp call
    obtain ⟨t,auth⟩ := (RegisterGuard.layout link.layout).iff.mpr cfg
    have mapping := link.view.mapping t auth
    obtain ⟨w,op⟩ := RegisterNode.funded mapping ready addr paid
    have alloc := (RegisterNode.paid mapping ready op).2.2
    obtain ⟨post,last,_⟩ := (finish (link.inputs t b w auth op) link.layout.size alloc.zero b).2 good
    refine ⟨post,?_⟩
    rw [RegisterTree.run link.view]
    exact ⟨ready,t,b,w,auth,op,last⟩

theorem committed (link : Linked s i xs x e o a d y side shard) (hash : Registry.Digest)
    {post : SvmState} (ok : Register.entry i s = .ok () post) :
    Effects s post x e hash o a d y side shard := by
  rw [rootRoute link.serialized link.count side shard link.bytes,link.slotsEq] at ok
  exact committedAt link hash ok

theorem accepted (link : Linked s i xs x e o a d y side shard) (hash : Registry.Digest) :
    (∃ post, Register.entry i s = .ok () post) ↔ Allowed s x e hash o a d y side shard := by
  rw [rootRoute link.serialized link.count side shard link.bytes,link.slotsEq]
  exact acceptedAt link hash

def Receipt (s : SvmState) (x : Slots) (e : Env) (hash : Registry.Digest) (o a d y : Raw)
    (side : UInt8) (shard : UInt16) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s x e hash o a d y side shard ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post x e hash o a d y side shard

theorem receipt (link : Linked s i xs x e o a d y side shard) (hash : Registry.Digest) :
    Receipt s x e hash o a d y side shard (Register.entry i s) := by
  cases step : Register.entry i s with
  | ok v post => cases v;exact committed link hash step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link hash).mpr h
    rw [step] at ok
    contradiction

end Program.RegisterRootEntry
