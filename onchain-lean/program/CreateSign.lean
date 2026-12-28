import CreateSignStore

namespace Program.CreateSign
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateSingle

/-! Parse the signing-domain entry and characterize the executable
creation path up to the two external responses. -/

abbrev tag : Bytes := [62,83,162,51,66,75,126,213]
def ix (chain : Key) : Bytes := tag ++ asBytes chain
def seeds (dom : Raw) := [Creation.seed "sign",asBytes dom.account.key]
def initialized (e : Env) (dom p : Raw) (chain : Key) (b : UInt8) : Raw :=
  {p with account := {p.account with program := e.runtime.clearing},
          data := CreateSignStore.record dom.account.key chain b}

theorem host (e : Env) (a cfg dom p y out : Raw) (chain : Key) :
    Creation.dispatch e (ix chain) [a,cfg,dom,p,y] = some [a,cfg,dom,out,y] ↔
      GovernContract.Root e a cfg dom ∧ Ready a p y 0 ∧ chain ≠ 0 ∧
      ∃ b, e.derive (seeds dom) = some (p.account.key,b) ∧ out = initialized e dom p chain b := by
  have header : (ix chain).take 8 = tag := rfl
  have data : (ix chain).drop 8 = asBytes chain := rfl
  have n : (ix chain).length = 40 := by simp [ix,tag,asBytes,width]
  have size : (asBytes chain).length = 32 := width ..
  have decoded : decode (asBytes chain) ≠ 0 ↔ chain ≠ 0 := by
    rw [asBytes,roundTrip _ _ chain.isLt]
    exact not_congr (BitVec.toNat_inj (x := chain) (y := (0 : Key)))
  rw [← GovernContract.root_iff]
  simp [Creation.dispatch,header,n,data,Creation.signing,guard,Option.bind_eq_some_iff,
    Creation.init_iff,Ready,initialized,CreateSignStore.record,tag,size,seeds,decoded]
  constructor
  · rintro ⟨r,g,d,k,o,w,x,z,h⟩
    exact ⟨⟨g,d⟩,⟨r,w,o,z,x⟩,k,h⟩
  · rintro ⟨⟨g,d⟩,⟨r,w,o,z,x⟩,k,h⟩
    exact ⟨r,g,d,k,o,w,x,z,h⟩

abbrev buf (s : SvmState) := s.stackSp-160

def args (s : SvmState) (dom : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := OwnerScratch.pair (t.writeU32 (p+145) 0x6e676973) p 0 (p+145) 4
  OwnerScratch.pair u p 16 (AccountView.keyPtr dom) 32

def setup (dom d pid : Ptr) : SolanaM (Ptr × UInt8) := do
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x6e676973
  Owner.seed seeds 0 (seeds+145) 4
  Owner.seed seeds 16 (AccountView.keyPtr dom) 32
  let b ← Create.find d pid seeds 2
  return (seeds,b)

theorem setupStep (s : SvmState) (dom d pid : Ptr) :
    setup dom d pid s = (Create.find d pid (buf s) 2 >>= fun b => pure (buf s,b)) (args s dom) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU32,rawStoreU32,storeU64,rawStoreU64,
    args,OwnerScratch.pair]

def complete (dom d msg : Ptr) (b : UInt8) : SolanaM Unit := do
  SolanaM.require (← Create.nonzero (msg+8)) 6002
  CreateSignStore.save d (AccountView.keyPtr dom) (msg+8) b

theorem parts (g dom d sys pid msg : Ptr) :
    Create.signing g dom d sys pid msg = (do
      Create.fresh g d sys
      let bs ← setup dom d pid
      Create.invoke g d sys pid 76 bs.1
      complete dom d msg bs.2 : SolanaM Unit) := by
  simp only [setup,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

theorem run {s : SvmState} {g d sys pid : Ptr} {a p y : Raw}
    (link : Linked s g d sys a p y 0) (dom msg : Ptr) (post : SvmState) :
    Create.signing g dom d sys pid msg s = .ok () post ↔
    ∃ b w, Opened s (args s dom) w g d sys pid (buf s) 2 76 b ∧
      complete dom d msg b w = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  simp only [fresh link,and_assoc,exists_and_left,exists_eq_left]
  simp only [bind_ok_iff,setupStep,pure_ok_iff,OwnerContext.one,Opened,fresh link]
  constructor
  · rintro ⟨ready,_,u,⟨b,t,ok,rfl,rfl⟩,w,call,last⟩
    exact ⟨b,w,⟨⟨ready,trivial⟩,_,ok,call⟩,last⟩
  · rintro ⟨b,w,⟨⟨ready,_⟩,t,ok,call⟩,last⟩
    exact ⟨ready,_,_,⟨b,t,ok,rfl,rfl⟩,w,call,last⟩

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev cfg (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev domainPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev dst (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 3
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 4
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 40
abbrev message := OwnerPair.message
abbrev root (i : Ptr) (xs : List SerializedAccSpec) := GovernRoute.root i xs 40
abbrev issue (i : Ptr) (xs : List SerializedAccSpec) :=
  Create.signing (payer i xs) (domainPtr i xs) (dst i xs) (system i xs) (program i xs) (message i xs)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 40) (count : xs.length = 5)
    (selector : s.readU64 (message i xs) = 0xd57e4b4233a2533e) :
    Create.entry i s = (root i xs >>= fun _ => issue i xs) s := by
  have num : Input.numAccounts i s = .ok 5 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse5_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  unfold message OwnerPair.message at selector
  simp only [Create.entry,Bind.bind,SolanaM.bind,num,parse,
    show ((5:UInt64) == 9) = false by decide,show ((5:UInt64) == 3) = false by decide,
    show ((5:UInt64) == 4) = false by decide,show ((5:UInt64) == 6) = false by decide,
    show ((40:UInt64) == 10) = false by decide,show ((40:UInt64) == 26) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ok,loadU64,rawLoadU64,UInt64.add_zero,selector]

structure Readback (w : SvmState) (dom d msg : Ptr) (domainKey chain : Key) : Prop where
  domain : OwnerImage.BytesAt w (AccountView.keyPtr dom) (asBytes domainKey)
  genesis : OwnerImage.BytesAt w (msg+8) (asBytes chain)
  left : (AccountView.keyPtr dom).toNat + 32 ≤ (AccountView.dataPtr d).toNat
  right : (AccountView.dataPtr d).toNat + 76 ≤ (msg+8).toNat

theorem finish {w : SvmState} {dom d msg : Ptr} {domainKey chain : Key}
    (h : Readback w dom d msg domainKey chain)
    (zeros : OwnerImage.BytesAt w (AccountView.dataPtr d) (Creation.zeros 76)) (b : UInt8) :
    (chain = 0 → complete dom d msg b w = .err 6002 w) ∧
    (chain ≠ 0 → ∃ post, complete dom d msg b w = .ok () post ∧
      StoreImage.Updated w post (AccountView.dataPtr d) (CreateSignStore.record domainKey chain b)) := by
  have im : AccountImage.KeyAt w (msg+8) chain := h.genesis.data
  have nz := CreateSignStore.nonzero im
  simp only [complete,Bind.bind,SolanaM.bind,nz]
  constructor
  · intro zero
    rw [decide_eq_false (show ¬chain ≠ 0 from fun h => h zero)]
    rfl
  · intro valid
    rw [decide_eq_true valid]
    exact CreateSignStore.written zeros (by simp [Creation.zeros]) h.domain h.genesis h.left h.right b

end Program.CreateSign
