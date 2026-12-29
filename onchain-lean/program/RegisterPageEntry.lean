import RegisterPageRoute

namespace Program.RegisterPageEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage RegisterTree RegisterPage RegisterPageRoute RegisterPageFinish CreateBank

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (x : Slots) (e : Env)
    (o a d y : Raw) (id : UInt64) (size : Ptr := 16) : Prop where
  serialized : ValidSerializedInput s i xs size
  count : xs.length = 4
  slotsEq : slots i xs size = x
  bytes : BytesAt s (OwnerPair.message i xs) (ix id)
  fresh : CreateFresh.Linked s x.g x.dst x.sys o d y 0
  mapping : ∀ t, auth x s = .ok () t →
    CreateSingle.Mapping s (args x t) x.g x.dst x.sys x.pid (buf t) 5 4393 e o d y (seeds a id)
  directory : RegisterGuard.Directory s x.src x.pid e a
  inputs : ∀ t b w, auth x s = .ok () t → opened s t w x b → Readback w x a d id

def Allowed (s : SvmState) (x : Slots) (e : Env) (hash : Registry.Digest) (o a d y : Raw)
    (id : UInt64) :=
  cost s 4393 ≤ funds s x.g ∧
    ∃ par out ev, Registry.dispatch e hash (ix id) [o,a,d,y] = some ([o,par,out,y],[ev])

def Effects (s post : SvmState) (x : Slots) (e : Env) (hash : Registry.Digest) (o a d y : Raw)
    (id : UInt64) :=
  cost s 4393 ≤ funds s x.g ∧ funds post x.g = funds s x.g - cost s 4393 ∧
  funds post x.dst = cost s 4393 ∧ funds post x.g + funds post x.dst = funds s x.g ∧
  valid a id ∧
  ∃ w par out ev, Registry.dispatch e hash (ix id) [o,a,d,y] = some ([o,par,out,y],[ev]) ∧
    Allocated w x.g x.dst x.pid 4393 o.account.key e.runtime.clearing (funds s x.g) (cost s 4393) ∧
    Posted w post x par out.data ev ∧ RegisterChildWrite.Marked a par (Registry.biased id.toNat) ∧
    out.data.drop 33 = Creation.zeros 4360 ∧ ev = event a d id

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {x : Slots} {e : Env}
    {o a d y : Raw} {id : UInt64}

theorem committedAt {size : Ptr} (link : Linked s i xs x e o a d y id size) (hash : Registry.Digest)
    {post : SvmState} (ok : RegisterPageRoute.issue x s = .ok () post) :
    Effects s post x e hash o a d y id := by
  rw [RegisterPageRoute.run link.fresh] at ok
  obtain ⟨t,b,w,okDir,op,last⟩ := ok
  have cfg := (RegisterGuard.directory link.directory).iff.mp ⟨t,okDir⟩
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := CreateSingle.allocation (link.mapping t okDir) op
  obtain ⟨refuse,done⟩ := RegisterPageFinish.finish (link.inputs t b w okDir op) link.directory.size alloc.zero b
  have good : valid a id = true := by
    apply Classical.byContradiction
    intro bad
    rw [refuse bad] at last
    contradiction
  obtain ⟨out,step,saved⟩ := done good
  rw [last] at step
  cases step
  have g := saved.payer.trans alloc.debit
  have credit := saved.dest.trans alloc.credit
  exact ⟨paid,g,credit,by rw [g,credit,Nat.sub_add_cancel paid],good,w,Registry.mark a (Registry.biased id.toNat),
    initialized e a d id b,event a d id,(host _ _ _ _ _ _ _ _ _ _).mpr
      ⟨ready,cfg,good,rfl,rfl,b,addr,rfl⟩,alloc,saved,Registry.marked a (Registry.biased id.toNat) link.directory.size,
    empty link.directory.size id b,rfl⟩

theorem acceptedAt {size : Ptr} (link : Linked s i xs x e o a d y id size) (hash : Registry.Digest) :
    (∃ post, RegisterPageRoute.issue x s = .ok () post) ↔ Allowed s x e hash o a d y id := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,_,par,out,ev,call,_⟩ := committedAt link hash ok
    exact ⟨paid,par,out,ev,call⟩
  · rintro ⟨paid,par,out,ev,call⟩
    obtain ⟨ready,cfg,good,_,_,b,addr,_⟩ := (host _ _ _ _ _ _ _ _ _ _).mp call
    obtain ⟨t,okDir⟩ := (RegisterGuard.directory link.directory).iff.mpr cfg
    have mapping := link.mapping t okDir
    obtain ⟨w,op⟩ := (CreateSingle.admissible (b := b) mapping).mpr ⟨ready,addr,paid⟩
    have alloc := (CreateSingle.allocation mapping op).2
    obtain ⟨post,last,_⟩ := (RegisterPageFinish.finish (link.inputs t b w okDir op) link.directory.size alloc.zero b).2 good
    refine ⟨post,?_⟩
    rw [RegisterPageRoute.run link.fresh]
    exact ⟨t,b,w,okDir,op,last⟩

theorem committed (link : Linked s i xs x e o a d y id) (hash : Registry.Digest)
    {post : SvmState} (ok : Register.entry i s = .ok () post) :
    Effects s post x e hash o a d y id := by
  rw [pageRoute link.serialized link.count id link.bytes,link.slotsEq] at ok
  exact committedAt link hash ok

theorem accepted (link : Linked s i xs x e o a d y id) (hash : Registry.Digest) :
    (∃ post, Register.entry i s = .ok () post) ↔ Allowed s x e hash o a d y id := by
  rw [pageRoute link.serialized link.count id link.bytes,link.slotsEq]
  exact acceptedAt link hash

def Receipt (s : SvmState) (x : Slots) (e : Env) (hash : Registry.Digest) (o a d y : Raw)
    (id : UInt64) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s x e hash o a d y id ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post x e hash o a d y id

theorem receipt (link : Linked s i xs x e o a d y id) (hash : Registry.Digest) :
    Receipt s x e hash o a d y id (Register.entry i s) := by
  cases step : Register.entry i s with
  | ok v post => cases v;exact committed link hash step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link hash).mpr h
    rw [step] at ok
    contradiction

end Program.RegisterPageEntry
