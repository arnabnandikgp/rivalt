import CreateIsoGuard

namespace Program.CreateIso
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateSingle

/-! The position address uses the parent address, market id and both
sub-id bytes. The parent and new position are separate outputs. -/

abbrev tag : Bytes := [200,131,91,231,9,201,110,148]
def ix (sub : UInt16) : Bytes := tag ++ encode 2 sub.toNat
def seeds (a m : Raw) (sub : UInt16) :=
  [Creation.seed "iso",asBytes a.account.key,field m 42 4,encode 2 sub.toNat]
def initialized (e : Env) (a m p : Raw) (sub : UInt16) (b : UInt8) :=
  {p with account := {p.account with program := e.runtime.clearing},
          data := CreateIsoStore.record a.account.key (field m 42 4) sub b}

def Conditions (e : Env) (o a m : Raw) (rev : UInt64) :=
  CreateIsoGuard.Valid e o a m ∧ Wire.read a.data 99 2 + 1 < 65536 ∧
  Transfer.next (word a 101) = some rev

theorem host (e : Env) (o a m p y par out : Raw) (sub : UInt16) :
    Creation.dispatch e (ix sub) [o,a,m,p,y] = some [o,par,m,out,y] ↔
      Ready o p y 0 ∧ ∃ b rev, e.derive (seeds a m sub) = some (p.account.key,b) ∧
        Conditions e o a m rev ∧ par = CreateIsoParent.parent a rev ∧
        out = initialized e a m p sub b := by
  have head : (ix sub).take 8 = tag := rfl
  have n : (ix sub).length = 10 := by simp [ix,tag,width]
  have num : UInt16.ofNat (Wire.read (ix sub) 8 2) = sub := by
    have eq : ((ix sub).drop 8).take 2 = encode 2 sub.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ sub.toNat_lt,UInt16.ofNat_toNat]
  simp [Creation.dispatch,head,n,num,Creation.isolated,guard,Option.bind_eq_some_iff,
    Creation.init_iff,Ready,initialized,CreateIsoStore.record,seeds,tag,Conditions,
    CreateIsoGuard.Valid,CreateIsoGuard.Active,CreateIsoGuard.enabled,CreateIsoGuard.seeds,
    CreateLayoutGuard.Listed,CreateIsoParent.parent]
  constructor
  · rintro ⟨pay,⟨recA,k,w,mode,status,live,n,recM,dom⟩,room,v,next,⟨prog,wr,x,z,b,addr,ip⟩,parEq⟩
    exact ⟨⟨pay,wr,prog,z,x⟩,b,addr,v,⟨⟨⟨recA,k,w,live,n⟩,recM,dom.symm,mode,status⟩,
      Nat.succ_lt_succ room,next⟩,parEq.symm,ip⟩
  · rintro ⟨⟨pay,wr,prog,z,x⟩,b,addr,v,⟨⟨⟨recA,k,w,live,n⟩,recM,dom,mode,status⟩,room,next⟩,parEq,ip⟩
    exact ⟨pay,⟨recA,k,w,mode,status,live,n,recM,dom.symm⟩,Nat.lt_of_succ_lt_succ room,
      v,next,⟨prog,wr,x,z,b,addr,ip⟩,parEq.symm⟩

abbrev buf (s : SvmState) := s.stackSp-160

def args (s : SvmState) (ma m msg : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := OwnerScratch.pair (t.writeU32 (p+145) 0x6f7369) p 0 (p+145) 3
  let u := OwnerScratch.pair u p 16 (AccountView.keyPtr ma) 32
  let u := OwnerScratch.pair u p 32 (AccountView.dataPtr m+42) 4
  OwnerScratch.pair u p 48 (msg+8) 2

def setup (ma m d pid msg : Ptr) : SolanaM (Ptr × UInt8) := do
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x6f7369
  Owner.seed seeds 0 (seeds+145) 3
  Owner.seed seeds 16 (AccountView.keyPtr ma) 32
  Owner.seed seeds 32 (AccountView.dataPtr m+42) 4
  Owner.seed seeds 48 (msg+8) 2
  let b ← Create.find d pid seeds 4
  return (seeds,b)

theorem setupStep (s : SvmState) (ma m d pid msg : Ptr) :
    setup ma m d pid msg s = (Create.find d pid (buf s) 4 >>= fun b => pure (buf s,b)) (args s ma m msg) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU32,rawStoreU32,storeU64,rawStoreU64,
    args,OwnerScratch.pair]

def complete (g ma m d pid msg : Ptr) (b : UInt8) : SolanaM Unit := do
  CreateIsoGuard.authorize g ma m pid
  CreateIsoParent.advance (AccountView.dataPtr ma)
  CreateIsoStore.save d (AccountView.keyPtr ma) msg (AccountView.dataPtr m+42) b

theorem parts (g ma m d sys pid msg : Ptr) :
    Create.isolated g ma m d sys pid msg = (do
      Create.fresh g d sys
      let bs ← setup ma m d pid msg
      Create.invoke g d sys pid 157 bs.1
      complete g ma m d pid msg bs.2 : SolanaM Unit) := by
  simp only [setup,complete,CreateIsoGuard.authorize,CreateIsoGuard.crossCheck,CreateIsoParent.advance,
    GovernRole.assoc,CreateInvoke.pureBind]
  rfl

theorem run {s : SvmState} {g d sys pid : Ptr} {a p y : Raw}
    (link : Linked s g d sys a p y 0) (ma m msg : Ptr) (post : SvmState) :
    Create.isolated g ma m d sys pid msg s = .ok () post ↔
    ∃ b w, Opened s (args s ma m msg) w g d sys pid (buf s) 4 157 b ∧
      complete g ma m d pid msg b w = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  simp only [fresh link,and_assoc,exists_and_left,exists_eq_left]
  simp only [bind_ok_iff,setupStep,pure_ok_iff,OwnerContext.one,Opened,fresh link]
  constructor
  · rintro ⟨ready,_,u,⟨b,t,ok,rfl,rfl⟩,w,call,last⟩
    exact ⟨b,w,⟨⟨ready,trivial⟩,_,ok,call⟩,last⟩
  · rintro ⟨b,w,⟨⟨ready,_⟩,t,ok,call⟩,last⟩
    exact ⟨ready,_,_,⟨b,t,ok,rfl,rfl⟩,w,call,last⟩

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev marginPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev marketPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev dst (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 3
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 4
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 10
abbrev message := OwnerPair.message
abbrev issue (i : Ptr) (xs : List SerializedAccSpec) :=
  Create.isolated (payer i xs) (marginPtr i xs) (marketPtr i xs) (dst i xs) (system i xs)
    (program i xs) (message i xs)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 10) (count : xs.length = 5)
    (selector : s.readU64 (message i xs) = 0x946ec909e75b83c8) :
    Create.entry i s = issue i xs s := by
  have num : Input.numAccounts i s = .ok 5 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse5_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  unfold message OwnerPair.message at selector
  simp only [Create.entry,Bind.bind,SolanaM.bind,num,parse,
    show ((5:UInt64) == 9) = false by decide,show ((5:UInt64) == 3) = false by decide,
    show ((5:UInt64) == 4) = false by decide,show ((5:UInt64) == 6) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,selector]
  unfold issue payer marginPtr marketPtr dst system program message OwnerPair.program OwnerPair.message
  cases Create.isolated (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (accPtr i xs 3)
    (accPtr i xs 4) (afterAccsPtr i xs+8+10) (afterAccsPtr i xs+8) s <;> rfl

end Program.CreateIso
