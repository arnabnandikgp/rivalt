import RegisterChildWrite

namespace Program.RegisterChildEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage CreateBank RegisterChild RegisterTree RegisterChildWrite

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (x : Slots) (e : Env)
    (o a d y : Raw) (level : UInt8) (path : UInt64) (size : Ptr := 17) : Prop where
  serialized : ValidSerializedInput s i xs size
  count : xs.length = 4
  slotsEq : slots i xs size = x
  bytes : BytesAt s (OwnerPair.message i xs) (ix level path)
  view : View s x (child x) e o d y (seeds a level path)
  directory : RegisterGuard.Directory s x.src x.pid e a
  inputs : ∀ t b w, (child x).check s = .ok () t → Open t w x (child x) b → Readback w x a level path

def Allowed (s : SvmState) (x : Slots) (e : Env) (hash : Registry.Digest) (o a d y : Raw)
    (level : UInt8) (path : UInt64) :=
  cost s 34 ≤ funds s x.g ∧
    ∃ par out, Registry.dispatch e hash (ix level path) [o,a,d,y] = some ([o,par,out,y],[])

theorem empty (a : Raw) (level b : UInt8) (path : UInt64) (len : a.data.length = 34) :
    Wire.read (RegisterChild.record a level path b) 26 8 = 0 := by
  have tail : (RegisterChild.record a level path b).drop 26 = Creation.zeros 8 := by
    rw [RegisterChild.record,← List.append_assoc,List.drop_left' (by simp [field,len,payload,width])]
  rw [Wire.read,tail]
  decide

def Effects (s post : SvmState) (x : Slots) (e : Env) (hash : Registry.Digest) (o a d y : Raw)
    (level : UInt8) (path : UInt64) :=
  cost s 34 ≤ funds s x.g ∧ funds post x.g = funds s x.g - cost s 34 ∧
  funds post x.dst = cost s 34 ∧ funds post x.g + funds post x.dst = funds s x.g ∧
  valid a level path ∧
  ∃ w par out, Registry.dispatch e hash (ix level path) [o,a,d,y] = some ([o,par,out,y],[]) ∧
    Allocated w x.g x.dst x.pid 34 o.account.key e.runtime.clearing (funds s x.g) (cost s 34) ∧
    Saved w post x par out.data ∧ Marked a par path.toNat ∧ Wire.read out.data 26 8 = 0

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {x : Slots} {e : Env}
    {o a d y : Raw} {level : UInt8} {path : UInt64}

theorem committedAt {size : Ptr} (link : Linked s i xs x e o a d y level path size) (hash : Registry.Digest)
    {post : SvmState} (ok : RegisterTree.issue x (child x) s = .ok () post) :
    Effects s post x e hash o a d y level path := by
  rw [RegisterTree.run link.view] at ok
  obtain ⟨ready,t,b,w,auth,op,last⟩ := ok
  have cfg := (RegisterGuard.directory link.directory).iff.mp ⟨t,auth⟩
  obtain ⟨addr,paid,alloc⟩ := RegisterNode.paid (link.view.mapping t auth) ready op
  obtain ⟨refuse,done⟩ := RegisterChildWrite.finish (link.inputs t b w auth op) link.directory.size alloc.zero b
  have good : valid a level path = true := by
    apply Classical.byContradiction
    intro bad
    rw [refuse bad] at last
    contradiction
  obtain ⟨out,step,saved⟩ := done good
  rw [last] at step
  cases step
  have g := saved.payer.trans alloc.debit
  have credit := saved.dest.trans alloc.credit
  exact ⟨paid,g,credit,by rw [g,credit,Nat.sub_add_cancel paid],good,w,Registry.mark a path.toNat,
    initialized e a d level path b,(host _ _ _ _ _ _ _ _ _ _ link.directory.size).mpr
      ⟨ready,cfg,good,rfl,b,addr,rfl⟩,alloc,saved,Registry.marked a path.toNat link.directory.size,
    empty a level b path link.directory.size⟩

theorem acceptedAt {size : Ptr} (link : Linked s i xs x e o a d y level path size) (hash : Registry.Digest) :
    (∃ post, RegisterTree.issue x (child x) s = .ok () post) ↔ Allowed s x e hash o a d y level path := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,_,par,out,call,_⟩ := committedAt link hash ok
    exact ⟨paid,par,out,call⟩
  · rintro ⟨paid,par,out,call⟩
    obtain ⟨ready,cfg,good,_,b,addr,_⟩ := (host _ _ _ _ _ _ _ _ _ _ link.directory.size).mp call
    obtain ⟨t,auth⟩ := (RegisterGuard.directory link.directory).iff.mpr cfg
    have mapping := link.view.mapping t auth
    obtain ⟨w,op⟩ := RegisterNode.funded mapping ready addr paid
    have alloc := (RegisterNode.paid mapping ready op).2.2
    obtain ⟨post,last,_⟩ := (RegisterChildWrite.finish (link.inputs t b w auth op) link.directory.size alloc.zero b).2 good
    refine ⟨post,?_⟩
    rw [RegisterTree.run link.view]
    exact ⟨ready,t,b,w,auth,op,last⟩

theorem committed (link : Linked s i xs x e o a d y level path) (hash : Registry.Digest)
    {post : SvmState} (ok : Register.entry i s = .ok () post) :
    Effects s post x e hash o a d y level path := by
  rw [childRoute link.serialized link.count level path link.bytes,link.slotsEq] at ok
  exact committedAt link hash ok

theorem accepted (link : Linked s i xs x e o a d y level path) (hash : Registry.Digest) :
    (∃ post, Register.entry i s = .ok () post) ↔ Allowed s x e hash o a d y level path := by
  rw [childRoute link.serialized link.count level path link.bytes,link.slotsEq]
  exact acceptedAt link hash

def Receipt (s : SvmState) (x : Slots) (e : Env) (hash : Registry.Digest) (o a d y : Raw)
    (level : UInt8) (path : UInt64) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s x e hash o a d y level path ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post x e hash o a d y level path

theorem receipt (link : Linked s i xs x e o a d y level path) (hash : Registry.Digest) :
    Receipt s x e hash o a d y level path (Register.entry i s) := by
  cases step : Register.entry i s with
  | ok v post => cases v;exact committed link hash step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link hash).mpr h
    rw [step] at ok
    contradiction

end Program.RegisterChildEntry
