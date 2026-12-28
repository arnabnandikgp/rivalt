import CreateLayoutGuard

namespace Program.CreateLayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateSingle CreateLayoutGuard CreateLayoutStore

/-! Creation of a risk layout checks protocol and market before the
System call, then reads the tick, shard count and aggregate cap. -/

abbrev tag : Bytes := [1,83,85,71,13,123,34,84]
def ix (tick : UInt64) (shards : UInt16) (cap : UInt64) : Bytes := tag ++ terms tick shards cap
def seeds (m : Raw) := [Creation.seed "risk_layout",field m 42 4]
def initialized (e : Env) (m p : Raw) (tick : UInt64) (shards : UInt16) (cap : UInt64) (b : UInt8) :=
  {p with account := {p.account with program := e.runtime.clearing},
          data := CreateLayoutStore.record (field m 10 36) (terms tick shards cap) b}

theorem host (e : Env) (a c m p y out : Raw) (tick cap : UInt64) (shards : UInt16) :
    Creation.dispatch e (ix tick shards cap) [a,c,m,p,y] = some [a,c,m,out,y] ↔
      Ready a p y 0 ∧ Root e a c ∧ Listed e m ∧ limits tick shards cap ∧
      ∃ b, e.derive (seeds m) = some (p.account.key,b) ∧ out = initialized e m p tick shards cap b := by
  have header : (ix tick shards cap).take 8 = tag := rfl
  have n : (ix tick shards cap).length = 26 := by simp [ix,tag,size]
  have one : Wire.read (ix tick shards cap) 8 8 = tick.toNat := by
    have eq : ((ix tick shards cap).drop 8).take 8 = encode 8 tick.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ tick.toNat_lt]
  have two : Wire.read (ix tick shards cap) 16 2 = shards.toNat := by
    have eq : ((ix tick shards cap).drop 16).take 2 = encode 2 shards.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ shards.toNat_lt]
  have three : Wire.read (ix tick shards cap) 18 8 = cap.toNat := by
    have eq : ((ix tick shards cap).drop 18).take 8 = encode 8 cap.toNat := rfl
    rw [Wire.read,eq,roundTrip _ _ cap.toNat_lt]
  simp [Creation.dispatch,header,n,one,two,three,Creation.layout,_root_.guard,Option.bind_eq_some_iff,
    Creation.init_iff,Ready,Root,Listed,limits,initialized,CreateLayoutStore.record,terms,tag,seeds,
    authority,Creation.payer,and_assoc]
  intro signed _ _ _
  constructor
  · rintro ⟨_,c,k,m,t,u,v,n,o,w,x,z,h⟩
    exact ⟨w,o,z,x,c,k,m,t,u,v,Nat.pos_of_ne_zero n,h⟩
  · rintro ⟨w,o,z,x,c,k,m,t,u,v,n,h⟩
    exact ⟨signed,c,k,m,t,u,v,Nat.ne_of_gt n,o,w,x,z,h⟩

abbrev buf (s : SvmState) := s.stackSp-160

def args (s : SvmState) (m : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := (t.writeU64 (p+145) 0x79616c5f6b736972).writeU32 (p+153) 0x74756f
  let v := OwnerScratch.pair u p 0 (p+145) 11
  OwnerScratch.pair v p 16 (AccountView.dataPtr m+42) 4

def setup (m d pid : Ptr) : SolanaM (Ptr × UInt8) := do
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x79616c5f6b736972
  storeU32 seeds 153 0x74756f
  Owner.seed seeds 0 (seeds+145) 11
  Owner.seed seeds 16 (AccountView.dataPtr m+42) 4
  let b ← Create.find d pid seeds 2
  return (seeds,b)

theorem setupStep (s : SvmState) (m d pid : Ptr) :
    setup m d pid s = (Create.find d pid (buf s) 2 >>= fun b => pure (buf s,b)) (args s m) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU32,rawStoreU32,storeU64,rawStoreU64,
    args,OwnerScratch.pair]

def complete (m d msg : Ptr) (b : UInt8) : SolanaM Unit := do
  valid msg
  save d (AccountView.dataPtr m+10) (msg+8) b

theorem parts (g p m d sys pid msg : Ptr) :
    Create.layout g p m d sys pid msg = (do
      Create.fresh g d sys
      Create.protocolRecord g p pid
      Create.marketRecord m pid
      let bs ← setup m d pid
      Create.invoke g d sys pid 64 bs.1
      complete m d msg bs.2 : SolanaM Unit) := by
  simp only [setup,complete,valid,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev cfg (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev marketPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev dst (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 3
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 4
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 26
abbrev message := OwnerPair.message
abbrev root (i : Ptr) (xs : List SerializedAccSpec) :=
  Create.protocolRecord (payer i xs) (cfg i xs) (program i xs)
abbrev listedMarket (i : Ptr) (xs : List SerializedAccSpec) :=
  Create.marketRecord (marketPtr i xs) (program i xs)
abbrev issue (i : Ptr) (xs : List SerializedAccSpec) :=
  Create.layout (payer i xs) (cfg i xs) (marketPtr i xs) (dst i xs) (system i xs)
    (program i xs) (message i xs)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 26) (count : xs.length = 5)
    (selector : s.readU64 (message i xs) = 0x54227b0d47555301) :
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
    show ((26:UInt64) == 10) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,selector]
  unfold issue payer cfg marketPtr dst system program message OwnerPair.program OwnerPair.message
  cases Create.layout (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (accPtr i xs 3)
    (accPtr i xs 4) (afterAccsPtr i xs+8+26) (afterAccsPtr i xs+8) s <;> rfl

end Program.CreateLayout
