import ObserveFundFinish
import LeanSVM.Verify.ConstructiveCpiFwd

namespace Program.ObserveFundRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveTerms ObserveFundBank

def slots (i : Ptr) (xs : List SerializedAccSpec) (n : UInt64) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,accPtr i xs 4,accPtr i xs 5,
    accPtr i xs 6,accPtr i xs 7,accPtr i xs 8,OwnerPair.program i xs (33+4*n),OwnerPair.message i xs⟩

abbrev auth (x : Slots) := ObserveAccess.authorize x.g x.p x.d x.m x.st x.pid 6007
abbrev risk (x : Slots) := Govern.risk x.d x.m x.a x.pid

def execute (x : Slots) (n : UInt64) : SolanaM Unit := do
  auth x
  fund x
  accumulator x
  risk x
  ObserveFundFinish.issue x n

theorem route {s : SvmState} {i n : Ptr} {xs : List SerializedAccSpec} {ix : Bytes}
    (hv : ValidSerializedInput s i xs (33+4*n)) (length : xs.length = 9)
    (form : Form ix n) (im : BytesAt s (OwnerPair.message i xs) ix) :
    Observe.entry i s = execute (slots i xs n) n s := by
  have num : Input.numAccounts i s = .ok 9 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,length]
    rfl
  have size := form.size
  have parse := ConstructiveCpiFwd.parse9_valid hv (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0xe82dfe6548ec11f2 :=
    (AccountImage.tagEq im (by omega) _).mpr form.selector
  have code : s.readU8 (OwnerPair.message i xs+8) ≤ 1 :=
    UInt8.le_iff_toNat_le.mpr (by rw [compressed form im];exact form.compressed)
  have index : (s.readU32 (OwnerPair.message i xs+29)).toNat = n.toNat :=
    (read32 im 29 (by omega)).trans form.length
  have eq : (s.readU32 (OwnerPair.message i xs+29)).toUInt64 = n := by
    rw [← UInt64.toNat_inj,UInt32.toNat_toUInt64,index]
  have bound := (s.readU32 (OwnerPair.message i xs+29)).toNat_lt
  have big : (33+4*n:UInt64) ≥ 33 := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,UInt64.toNat_add,UInt64.toNat_mul,
      show (4:Ptr).toNat = 4 by rfl,show (33:Ptr).toNat = 33 by rfl]
    omega
  unfold OwnerPair.message at head code eq
  have start : Observe.initFunding i s = execute (slots i xs n) n s := by
    simp only [Observe.initFunding,Bind.bind,SolanaM.bind,parse,big,decide_true,ok,
      loadU64,rawLoadU64,loadU8,rawLoadU8,loadU32,rawLoadU32,UInt64.add_zero,head,code,
      beq_self_eq_true,Bool.true_and,eq]
    simp only [execute,auth,ObserveAccess.authorize,GovernRole.assoc]
    rfl
  simp only [Observe.entry,Bind.bind,SolanaM.bind,num,beq_self_eq_true,ite_true,start]
  cases execute (slots i xs n) n s <;> rfl

theorem run (s post : SvmState) (x : Slots) (n : UInt64) :
    execute x n s = .ok () post ↔
    ∃ t u v, auth x s = .ok () t ∧ Both t u x ∧ risk x u = .ok () v ∧
      ObserveFundFinish.issue x n v = .ok () post := by
  simp only [execute,bind_ok_iff,OwnerContext.one,Both]
  constructor
  · rintro ⟨t,ok,z,one,u,two,v,check,last⟩
    exact ⟨t,u,v,ok,⟨z,one,two⟩,check,last⟩
  · rintro ⟨t,u,v,ok,⟨z,one,two⟩,check,last⟩
    exact ⟨t,ok,z,one,u,two,v,check,last⟩

end Program.ObserveFundRoute
