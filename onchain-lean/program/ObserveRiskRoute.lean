import ObserveRiskWrite

namespace Program.ObserveRiskRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveRisk CreateSingle

structure Slots where
  g : Ptr
  p : Ptr
  d : Ptr
  m : Ptr
  st : Ptr
  dst : Ptr
  sys : Ptr
  pid : Ptr
  msg : Ptr

def slots (i : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,accPtr i xs 4,accPtr i xs 5,
    accPtr i xs 6,OwnerPair.program i xs 10,OwnerPair.message i xs⟩

abbrev buf (s : SvmState) := s.stackSp-160
def args (x : Slots) (s : SvmState) :=
  let p := buf s
  let u := {s with stackSp := p}
  let u := (u.writeU64 (p+145) 0x616e735f6b736972).writeU8 (p+153) 112
  let u := OwnerScratch.pair u p 0 (p+145) 9
  let u := OwnerScratch.pair u p 16 (AccountView.dataPtr x.d+10) 2
  OwnerScratch.pair u p 32 (AccountView.dataPtr x.m+42) 4

def setup (x : Slots) : SolanaM (Ptr × UInt8) := do
  let p ← stackAlloc 160
  storeU64 p 145 0x616e735f6b736972
  storeU8 p 153 112
  Owner.seed p 0 (p+145) 9
  Owner.seed p 16 (AccountView.dataPtr x.d+10) 2
  Owner.seed p 32 (AccountView.dataPtr x.m+42) 4
  let b ← Create.find x.dst x.pid p 3
  return (p,b)

theorem setupStep (x : Slots) (s : SvmState) :
    setup x s = (Create.find x.dst x.pid (buf s) 3 >>= fun b => pure (buf s,b)) (args x s) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU8,rawStoreU8,storeU64,rawStoreU64,
    args,OwnerScratch.pair]

abbrev auth (x : Slots) := ObserveAccess.authorize x.g x.p x.d x.m x.st x.pid 6004
abbrev issue (x : Slots) := Observe.risk x.g x.d x.m x.st x.dst x.sys x.pid
abbrev opened (s w : SvmState) (x : Slots) (b : UInt8) :=
  Opened s (args x s) w x.g x.dst x.sys x.pid (buf s) 3 243 b

def finish (x : Slots) (cap : UInt16) (b : UInt8) : SolanaM Unit := do
  let md := AccountView.dataPtr x.m
  let st := AccountView.dataPtr x.st
  let next ← validate md st cap
  ObserveRiskWrite.save x.dst (AccountView.keyPtr x.d) (AccountView.keyPtr x.m) md st cap b next

theorem parts (x : Slots) (cap : UInt16) :
    issue x cap = (do
      Create.fresh x.g x.dst x.sys
      let bs ← setup x
      Create.invoke x.g x.dst x.sys x.pid 243 bs.1
      finish x cap bs.2 : SolanaM Unit) := by
  simp only [setup,finish,validate,ObserveRisk.check,readTime,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

theorem run {s : SvmState} {x : Slots} {o a y : Raw}
    (h : CreateFresh.Linked s x.g x.dst x.sys o a y 0) (cap : UInt16) (post : SvmState) :
    issue x cap s = .ok () post ↔ ∃ b w, opened s w x b ∧ finish x cap b w = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  simp only [bind_ok_iff,setupStep,pure_ok_iff,OwnerContext.one,opened,Opened]
  constructor
  · rintro ⟨u,start,_,_,⟨b,v,lookup,rfl,rfl⟩,w,call,last⟩
    have same : u = s := ((CreateFresh.fresh h).mp start).2
    subst u
    exact ⟨b,w,⟨start,_,lookup,call⟩,last⟩
  · rintro ⟨b,w,⟨start,v,lookup,call⟩,last⟩
    exact ⟨s,start,_,_,⟨b,v,lookup,rfl,rfl⟩,w,call,last⟩

def execute (x : Slots) : SolanaM Unit := do
  auth x
  issue x (← loadU16 x.msg 8)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 10) (count : xs.length = 7) (cap : UInt16)
    (im : BytesAt s (OwnerPair.message i xs) (ix cap)) :
    Observe.entry i s = execute (slots i xs) s := by
  have n : Input.numAccounts i s = .ok 7 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse7_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0xec7b641c75a80439 :=
    (AccountImage.tagEq im (by simp [ix,tag]) _).mpr rfl
  unfold OwnerPair.message at head
  have main : Observe.initRisk i s = execute (slots i xs) s := by
    simp only [execute,auth,ObserveAccess.authorize,GovernRole.assoc]
    simp only [Observe.initRisk,Bind.bind,SolanaM.bind,parse,beq_self_eq_true,ok,loadU64,
      rawLoadU64,UInt64.add_zero,head]
    rfl
  simp only [Observe.entry,Bind.bind,SolanaM.bind,n,
    show ((7:UInt64) == 9) = false by decide,Bool.false_eq_true,ite_false,
    beq_self_eq_true,ite_true,main]
  cases execute (slots i xs) s <;> rfl

end Program.ObserveRiskRoute
