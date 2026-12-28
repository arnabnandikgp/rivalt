import RegisterResidual

namespace Program.RegisterResidualRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage CreateFresh CreateSingle RegisterResidual

abbrev buf (s : SvmState) := s.stackSp-168
def args (s : SvmState) (dom ma : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let t := t.writeU64 (p+145) 0x725f726564617274
  let t := t.writeU64 (p+153) 0x6c617564697365
  let u := OwnerScratch.pair (t.writeU16 (p+162) 0) p 0 (p+145) 15
  let u := OwnerScratch.pair u p 16 (AccountView.keyPtr dom) 32
  let u := OwnerScratch.pair u p 32 (AccountView.dataPtr ma+42) 32
  OwnerScratch.pair u p 48 (p+162) 2

def setup (dom ma d pid : Ptr) : SolanaM (Ptr × UInt8) := do
  let p ← stackAlloc 168
  storeU64 p 145 0x725f726564617274
  storeU64 p 153 0x6c617564697365
  storeU16 p 162 0
  Owner.seed p 0 (p+145) 15
  Owner.seed p 16 (AccountView.keyPtr dom) 32
  Owner.seed p 32 (AccountView.dataPtr ma+42) 32
  Owner.seed p 48 (p+162) 2
  let b ← Create.find d pid p 4
  return (p,b)

theorem setupStep (s : SvmState) (dom ma d pid : Ptr) :
    setup dom ma d pid s = (Create.find d pid (buf s) 4 >>= fun b => pure (buf s,b)) (args s dom ma) := by
  have alloc : stackAlloc 168 s = .ok (buf s) {s with stackSp := buf s} := rfl
  simp only [setup,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU16,rawStoreU16,storeU64,rawStoreU64,
    args,OwnerScratch.pair]

def before (dom ma pid : Ptr) : SolanaM Unit := do
  Create.domainRecord dom pid
  Owner.check ((← AccountView.dataLen ma) == 1698)

theorem domain {s : SvmState} {dom ma pid : Ptr} {e : Env} {d m : Raw}
    (h : CreateMargin.View s dom pid e d) (im : GovernInput.Image s ma m)
    (len : m.data.length = 1698) :
    GovernCheck.Spec s (before dom ma pid s) 88 (Governance.domain e d) := by
  let checkLen : SolanaM Unit := do Owner.check ((← AccountView.dataLen ma) == 1698)
  have last (t : SvmState) (_ : Create.domainRecord dom pid s = .ok () t)
      (frame : GovernInput.Frame s t 88) : GovernCheck.Spec t (checkLen t) 0 True := by
    have size := OwnerAdmission.readLength (GovernInput.after im frame).info 1698 len
    apply GovernCheck.asSpec
    intro u
    simp [checkLen,Owner.check,AccountView.dataLen,bind_ok_iff,require_ok_iff,size]
  exact GovernCheck.change (GovernCheck.combine (CreateMargin.checked h) last) (by simp)

theorem parts (g dom ma d sys pid : Ptr) :
    Register.residual g dom ma d sys pid = (do
      Create.fresh g d sys
      before dom ma pid
      let bs ← setup dom ma d pid
      Create.invoke g d sys pid 100 bs.1
      guards dom ma pid
      save dom ma d bs.2 : SolanaM Unit) := by
  simp only [before,setup,guards,checkLink,save,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

theorem run {s : SvmState} {g d sys pid : Ptr} {o a y : Raw}
    (h : CreateFresh.Linked s g d sys o a y 0) (dom ma : Ptr) (post : SvmState) :
    Register.residual g dom ma d sys pid s = .ok () post ↔
    ∃ t b w u, before dom ma pid s = .ok () t ∧
      Opened s (args t dom ma) w g d sys pid (buf t) 4 100 b ∧
      guards dom ma pid w = .ok () u ∧ save dom ma d b u = .ok () post := by
  rw [parts,bind_ok_iff,OwnerContext.one]
  conv => lhs; simp only [fresh h,and_assoc,exists_and_left,exists_eq_left]
  simp only [bind_ok_iff,setupStep,pure_ok_iff,OwnerContext.one,Opened,fresh h]
  constructor
  · rintro ⟨ready,t,auth,_,v,⟨b,z,ok,rfl,rfl⟩,w,call,u,check,last⟩
    exact ⟨t,b,w,u,auth,⟨⟨ready,trivial⟩,_,ok,call⟩,check,last⟩
  · rintro ⟨t,b,w,u,auth,⟨⟨ready,_⟩,v,ok,call⟩,check,last⟩
    exact ⟨ready,t,auth,_,_,⟨b,v,ok,rfl,rfl⟩,w,call,u,check,last⟩

abbrev payer (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 0
abbrev domainPtr (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 1
abbrev margin (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev dst (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 3
abbrev system (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 4
abbrev program (i : Ptr) (xs : List SerializedAccSpec) := OwnerPair.program i xs 8
abbrev beginStep (i : Ptr) (xs : List SerializedAccSpec) := before (domainPtr i xs) (margin i xs) (program i xs)
abbrev issue (i : Ptr) (xs : List SerializedAccSpec) :=
  Register.residual (payer i xs) (domainPtr i xs) (margin i xs) (dst i xs) (system i xs) (program i xs)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 8) (count : xs.length = 5)
    (im : BytesAt s (OwnerPair.message i xs) ix) : Register.entry i s = issue i xs s := by
  have num : Input.numAccounts i s = .ok 5 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse5_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0x0328e865046217c2 :=
    (AccountImage.tagEq im (by decide) _).mpr rfl
  unfold OwnerPair.message at head
  simp only [Register.entry,Bind.bind,SolanaM.bind,num,parse,show ((5:UInt64) == 6) = false by decide,
    Bool.false_eq_true,ite_false,beq_self_eq_true,ite_true,ok,loadU64,rawLoadU64,UInt64.add_zero,head]
  unfold issue payer domainPtr margin dst system program OwnerPair.program OwnerPair.message
  cases Register.residual (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2) (accPtr i xs 3)
    (accPtr i xs 4) (afterAccsPtr i xs+8+8) s <;> rfl

end Program.RegisterResidualRoute
