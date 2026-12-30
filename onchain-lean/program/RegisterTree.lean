import RegisterRoot

namespace Program.RegisterTree
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage CreateFresh CreateBank

/-! Both directory operations allocate a 34-byte node. They differ
in the source of the coordinates and how they update the parent. -/

structure Slots where
  g : Ptr
  src : Ptr
  dst : Ptr
  sys : Ptr
  pid : Ptr
  msg : Ptr

def slots (i : Ptr) (xs : List SerializedAccSpec) (n : Ptr) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,OwnerPair.program i xs n,
    OwnerPair.message i xs⟩

def setup (s : SvmState) (buf mid side shard level path : Ptr) :=
  let u := OwnerScratch.pair (s.writeU32 (buf+164) 0x72696472) buf 0 (buf+164) 4
  let u := OwnerScratch.pair u buf 16 mid 4
  let u := OwnerScratch.pair u buf 32 side 1
  let u := OwnerScratch.pair u buf 48 shard 2
  let u := OwnerScratch.pair u buf 64 level 1
  OwnerScratch.pair u buf 80 path 8

structure Plan where
  check : SolanaM Unit
  buf : SvmState → Ptr
  args : SvmState → SvmState
  finish : SolanaM Unit

def issue (x : Slots) (p : Plan) : SolanaM Unit := do
  Create.fresh x.g x.dst x.sys
  p.check
  fun t => (Register.allocate x.g x.dst x.sys x.pid (p.buf t) >>= fun _ => p.finish) (p.args t)

abbrev Open (t w : SvmState) (x : Slots) (p : Plan) (b : UInt8) :=
  RegisterNode.Open (p.args t) w x.g x.dst x.sys x.pid (p.buf t) b

structure View (s : SvmState) (x : Slots) (p : Plan) (e : Env) (o d y : Raw)
    (seeds : List Bytes) : Prop where
  fresh : CreateFresh.Linked s x.g x.dst x.sys o d y 0
  mapping : ∀ t, p.check s = .ok () t →
    RegisterNode.Mapping s (p.args t) x.g x.dst x.sys x.pid (p.buf t) e o d y seeds

variable {s : SvmState} {x : Slots} {p : Plan} {e : Env} {o d y : Raw} {seeds : List Bytes}

theorem run (h : View s x p e o d y seeds) (post : SvmState) :
    issue x p s = .ok () post ↔ Ready o d y 0 ∧
    ∃ t b w, p.check s = .ok () t ∧ Open t w x p b ∧
      p.finish (RegisterNode.header w x.dst b) = .ok () post := by
  rw [issue,bind_ok_iff,OwnerContext.one]
  conv => lhs; simp only [fresh h.fresh,and_assoc,exists_and_left,exists_eq_left]
  simp only [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨ready,t,auth,u,call,last⟩
    obtain ⟨b,w,op,rfl⟩ := (RegisterNode.allocate (h.mapping t auth) _).mp call
    exact ⟨ready,t,b,w,auth,op,last⟩
  · rintro ⟨ready,t,b,w,auth,op,last⟩
    exact ⟨ready,t,auth,_,(RegisterNode.allocate (h.mapping t auth) _).mpr ⟨b,w,op,rfl⟩,last⟩

def rootArgs (x : Slots) (s : SvmState) :=
  let a := AccountView.dataPtr x.src
  let b := s.stackSp-184
  let t := {s with stackSp := b}
  let t := (t.writeU8 (b+168) 10).writeU64 (b+176) 0
  setup t b (a+42) (x.msg+8) (x.msg+9) (b+168) (b+176)

def root (x : Slots) : Plan :=
  ⟨Register.layout x.src x.pid,fun s => s.stackSp-184,rootArgs x,
    RegisterRoot.gate (AccountView.dataPtr x.src) x.msg >>= fun _ =>
    RegisterRoot.save (AccountView.dataPtr x.src) x.dst x.msg⟩

theorem parts (x : Slots) :
    Register.root x.g x.src x.dst x.sys x.pid x.msg = issue x (root x) := by
  rfl

theorem rootRoute {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 11) (count : xs.length = 4) (side : UInt8) (shard : UInt16)
    (im : BytesAt s (OwnerPair.message i xs) (RegisterRoot.ix side shard)) :
    Register.entry i s = issue (slots i xs 11) (root (slots i xs 11)) s := by
  have n : Input.numAccounts i s = .ok 4 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse4_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0x4177c7304478b8f5 :=
    (AccountImage.tagEq im (by simp [RegisterRoot.ix,RegisterRoot.tag]) _).mpr rfl
  unfold OwnerPair.message at head
  rw [← parts]
  unfold slots OwnerPair.program OwnerPair.message
  simp only [Register.entry,Bind.bind,SolanaM.bind,n,parse,
    show ((4:UInt64) == 6) = false by decide,show ((4:UInt64) == 5) = false by decide,
    show ((11:UInt64) == 8) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]
  cases Register.root (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (accPtr i xs 3)
    (afterAccsPtr i xs+8+11) (afterAccsPtr i xs+8) s <;> rfl

end Program.RegisterTree
