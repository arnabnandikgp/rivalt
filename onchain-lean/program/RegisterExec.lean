import RegisterGuard
import CreateIsoWrite

namespace Program.RegisterExec
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage CreateMarginStore CreateGrantStore CreateBank

/-! Cross and isolated execution membership share this first stage.
The System call precedes all portfolio and position checks. -/

abbrev disc : Ptr := 0xa82d6fe0ceb6c985
def seeds (a : Raw) := [Creation.seed "exec",asBytes a.account.key]
def buf (s : SvmState) := s.stackSp-152
def args (s : SvmState) (f : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := OwnerScratch.pair (t.writeU32 (p+145) 0x63657865) p 0 (p+145) 4
  OwnerScratch.pair u p 16 (AccountView.keyPtr f) 32

def save (f d : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init d disc b
  let out := AccountView.dataPtr d
  memcpy (out+10) (AccountView.keyPtr f) 32
  storeU64 out 108 1

def prefixBytes (x : Key) (b : UInt8) : Bytes := [133,201,182,206,224,111,45,168,7,b] ++ asBytes x
def base (x : Key) (b : UInt8) :=
  prefixBytes x b ++ Creation.zeros 66 ++ encode 8 1 ++ Creation.zeros 8
def record (x : Key) (dom : Bytes) (mode : UInt8) (id : Bytes) (shard : UInt16) (b : UInt8) :=
  prefixBytes x b ++ dom ++ [mode] ++ id ++ encode 2 shard.toNat ++ Creation.zeros 27 ++
    encode 8 1 ++ Creation.zeros 8

theorem written {s : SvmState} {f d : Ptr} {x : Key}
    (im : BytesAt s (AccountView.dataPtr d) (Creation.zeros 124))
    (key : BytesAt s (AccountView.keyPtr f) (asBytes x))
    (left : Apart (AccountView.dataPtr d) (AccountView.keyPtr f) 124 32) (b : UInt8) :
    ∃ t, save f d b s = .ok () t ∧ Updated s t (AccountView.dataPtr d) (base x b) ∧ t.stackSp = s.stackSp := by
  have len : (Creation.zeros 124).length = 124 := List.length_replicate
  have lx : (asBytes x).length = 32 := width ..
  have room : 10 ≤ (Creation.zeros 124).length := by rw [len];decide
  have init := start im room disc b
  have step := (CreateStore.init im room disc b).1
  obtain ⟨first,h⟩ := CreateMarginStore.append init key 10 32 (by simp [width]) lx
    (by decide) (by rw [len];decide) (by rw [len,lx];exact left)
  have gap := CreateIsoStore.pad h 66 (by simp [width,lx])
  have seq := StoreImage.word gap.2.data 108 1 (by rw [full gap,len];decide)
  have done := push gap (by simp [width,lx,Creation.zeros]) (by rw [width,len];decide) seq
  have all := done.2
  have n : ((encode 8 disc.toNat ++ [7,b] ++ asBytes x ++ Creation.zeros 66) ++
      encode 8 (1:UInt64).toNat).length = 116 := by simp [width,lx,Creation.zeros]
  have tail : (Creation.zeros 124).drop 116 = Creation.zeros 8 := by
    rw [Creation.zeros,List.drop_replicate];rfl
  rw [n,tail] at all
  refine ⟨_,?_,all,rfl⟩
  simp only [save,Bind.bind,SolanaM.bind,step,first]
  rfl

abbrev Open (s w : SvmState) (g f d sys pid : Ptr) (b : UInt8) :=
  CreateSingle.Opened s (args s f) w g d sys pid (buf s) 2 124 b

theorem run {s t : SvmState} {g f d sys pid : Ptr} {o dst y : Raw}
    (h : CreateFresh.Linked s g d sys o dst y 0) :
    Register.execution g f d sys pid s = .ok () t ↔
      ∃ b w, Open s w g f d sys pid b ∧ save f d b w = .ok () t := by
  have step : Register.execution g f d sys pid s =
      (Create.fresh g d sys >>= fun _ => fun u =>
        (Create.find d pid (buf u) 2 >>= fun b =>
          Create.invoke g d sys pid 124 (buf u) >>= fun _ => save f d b) (args u f)) s := by
    simp only [Register.execution,Bind.bind,SolanaM.bind,args,OwnerScratch.pair]
    cases Create.fresh g d sys s <;> rfl
  rw [step,bind_ok_iff,OwnerContext.one]
  conv => lhs; simp only [CreateFresh.fresh h,and_assoc,exists_and_left,exists_eq_left]
  simp only [Open,CreateSingle.Opened,CreateFresh.fresh h,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨ready,b,u,find,w,call,ok⟩
    exact ⟨b,w,⟨⟨ready,trivial⟩,_,find,call⟩,ok⟩
  · rintro ⟨b,w,⟨⟨ready,_⟩,u,find,call⟩,ok⟩
    exact ⟨ready,_,_,find,_,call,ok⟩

end Program.RegisterExec
