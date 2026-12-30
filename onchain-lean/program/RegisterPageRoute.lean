import RegisterPageFinish

namespace Program.RegisterPageRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage RegisterTree RegisterPage CreateFresh CreateSingle

abbrev buf (s : SvmState) := s.stackSp-160

def args (x : Slots) (s : SvmState) :=
  let a := AccountView.dataPtr x.src
  let p := buf s
  let u := {s with stackSp := p}
  let u := OwnerScratch.pair (u.writeU32 (p+145) 0x6b636974) p 0 (p+145) 4
  let u := OwnerScratch.pair u p 16 (a+10) 4
  let u := OwnerScratch.pair u p 32 (a+14) 1
  let u := OwnerScratch.pair u p 48 (a+15) 2
  OwnerScratch.pair u p 64 (x.msg+8) 8

def setup (x : Slots) : SolanaM (Ptr × UInt8) := do
  let a := AccountView.dataPtr x.src
  let p ← stackAlloc 160
  storeU32 p 145 0x6b636974
  Owner.seed p 0 (p+145) 4
  Owner.seed p 16 (a+10) 4
  Owner.seed p 32 (a+14) 1
  Owner.seed p 48 (a+15) 2
  Owner.seed p 64 (x.msg+8) 8
  let b ← Create.find x.dst x.pid p 5
  return (p,b)

theorem setupStep (x : Slots) (s : SvmState) :
    setup x s = (Create.find x.dst x.pid (buf s) 5 >>= fun b => pure (buf s,b)) (args x s) := by
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU32,rawStoreU32,storeU64,rawStoreU64,
    args,OwnerScratch.pair]

abbrev issue (x : Slots) := Register.page x.g x.src x.dst x.sys x.pid x.msg
abbrev auth (x : Slots) := Register.directory x.src x.pid
abbrev opened (s t w : SvmState) (x : Slots) (b : UInt8) :=
  Opened s (args x t) w x.g x.dst x.sys x.pid (buf t) 5 4393 b

theorem parts (x : Slots) :
    issue x = (do
      Create.fresh x.g x.dst x.sys
      auth x
      let bs ← setup x
      Create.invoke x.g x.dst x.sys x.pid 4393 bs.1
      RegisterPage.finish x bs.2 : SolanaM Unit) := by
  simp only [setup,RegisterPage.finish,gate,save,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

theorem run {s : SvmState} {x : Slots} {o d y : Raw}
    (h : CreateFresh.Linked s x.g x.dst x.sys o d y 0) (post : SvmState) :
    issue x s = .ok () post ↔ ∃ t b w, auth x s = .ok () t ∧
      opened s t w x b ∧ RegisterPage.finish x b w = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  conv => lhs; simp only [fresh h,and_assoc,exists_and_left,exists_eq_left]
  simp only [bind_ok_iff,setupStep,pure_ok_iff,OwnerContext.one,opened,Opened,fresh h]
  constructor
  · rintro ⟨ready,t,ok,_,v,⟨b,z,lookup,rfl,rfl⟩,w,call,last⟩
    exact ⟨t,b,w,ok,⟨⟨ready,trivial⟩,_,lookup,call⟩,last⟩
  · rintro ⟨t,b,w,ok,⟨⟨ready,_⟩,v,lookup,call⟩,last⟩
    exact ⟨ready,t,ok,_,_,⟨b,v,lookup,rfl,rfl⟩,w,call,last⟩

theorem pageRoute {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 16) (count : xs.length = 4) (id : UInt64)
    (im : BytesAt s (OwnerPair.message i xs) (RegisterPage.ix id)) :
    Register.entry i s = issue (slots i xs 16) s := by
  have n : Input.numAccounts i s = .ok 4 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse4_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0xc67afa5aa14a6114 :=
    (AccountImage.tagEq im (by simp [RegisterPage.ix,RegisterPage.tag]) _).mpr rfl
  unfold OwnerPair.message at head
  unfold issue slots OwnerPair.program OwnerPair.message
  simp only [Register.entry,Bind.bind,SolanaM.bind,n,parse,
    show ((4:UInt64) == 6) = false by decide,show ((4:UInt64) == 5) = false by decide,
    show ((16:UInt64) == 8) = false by decide,
    show ((16:UInt64) == 11) = false by decide,
    show ((16:UInt64) == 17) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]

end Program.RegisterPageRoute
