import CreateBank

namespace Program.CreateProtocol
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank
open OwnerPair (message program)

/-! Protocol initialization is special. Governance is checked after the
System call, so a wrong signer can attempt creation and must roll back. -/

abbrev ix : Bytes := [188,233,252,106,134,146,202,91]
abbrev buf (s : SvmState) := s.stackSp-160

def args (s : SvmState) :=
  let p := buf s
  let t := {s with stackSp := p}
  OwnerScratch.pair (t.writeU32 (p+145) 0x676663) p 0 (p+145) 3

abbrev search (s : SvmState) (pid : Ptr) := CreateFind.lookup (args s) (buf s) 1 pid
abbrev after (s u : SvmState) := CreateFind.finish u (buf s) 1

def initialized (e : Env) (g p : Raw) (b : UInt8) : Raw :=
  {p with account := {p.account with program := e.runtime.clearing}, data := CreateStore.protocolBytes b g.account.key}

theorem host (e : Env) (g p sys out : Raw) :
    Creation.dispatch e ix [g,p,sys] = some [g,out,sys] ↔
      Ready g p sys 0 ∧ g.account.key = Creation.localGov ∧
      ∃ b, e.derive [Creation.seed "cfg"] = some (p.account.key,b) ∧ out = initialized e g p b := by
  have header : ix.take 8 = ix := rfl
  have n : ix.length = 8 := rfl
  simp [Creation.dispatch,header,n,
    Creation.protocol,guard,Option.bind_eq_some_iff,
    Creation.init_iff,Ready,initialized,CreateStore.protocolBytes]
  constructor
  · rintro ⟨a,k,o,w,x,d,r⟩
    exact ⟨⟨a,w,o,d,x⟩,k,r⟩
  · rintro ⟨⟨a,w,o,d,x⟩,k,r⟩
    exact ⟨a,k,o,w,x,d,r⟩

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 8) (count : xs.length = 3)
    (tag : s.readU64 (message i xs) = 0x5bca92866afce9bc) :
    Create.entry i s =
      Create.protocol (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (program i xs 8) s := by
  have num : Input.numAccounts i s = .ok 3 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse3_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  unfold message at tag
  simp only [Create.entry,Bind.bind,SolanaM.bind,num,parse,
    show ((3:UInt64) == 9) = false by decide,Bool.false_eq_true,ite_false,beq_self_eq_true,
    ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,tag,program,message]
  cases Create.protocol (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2)
      (afterAccsPtr i xs+8+8) s <;> rfl

def tail (g d sys pid seeds : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.invoke g d sys pid 42 seeds
  Create.localKey (AccountView.keyPtr g)
  CreateStore.save d (AccountView.keyPtr g) b

def setup (d pid : Ptr) : SolanaM (Ptr × UInt8) := do
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x676663
  Owner.seed seeds 0 (seeds+145) 3
  let b ← Create.find d pid seeds 1
  return (seeds,b)

theorem setupStep (s : SvmState) (d pid : Ptr) :
    setup d pid s = (Create.find d pid (buf s) 1 >>= fun b => pure (buf s,b)) (args s) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU32,rawStoreU32,storeU64,rawStoreU64,
    args,OwnerScratch.pair]

theorem parts (g d sys pid : Ptr) :
    Create.protocol g d sys pid = (do
      Create.fresh g d sys
      let bs ← setup d pid
      tail g d sys pid bs.1 bs.2 : SolanaM Unit) := by
  simp only [setup,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

theorem run {s : SvmState} {g d sys pid : Ptr} {a p y : Raw}
    (link : Linked s g d sys a p y 0) (post : SvmState) :
    Create.protocol g d sys pid s = .ok () post ↔ Ready a p y 0 ∧
      ∃ b t, Create.find d pid (buf s) 1 (args s) = .ok b t ∧
        tail g d sys pid (buf s) b t = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  simp only [fresh link,and_assoc,exists_and_left,exists_eq_left]
  apply and_congr_right
  intro _
  simp only [bind_ok_iff,setupStep,pure_ok_iff]
  constructor
  · rintro ⟨_,_,⟨b,t,ok,rfl,rfl⟩,last⟩
    exact ⟨b,_,ok,last⟩
  · rintro ⟨b,t,ok,last⟩
    exact ⟨_,_,⟨b,t,ok,rfl,rfl⟩,last⟩

end Program.CreateProtocol
