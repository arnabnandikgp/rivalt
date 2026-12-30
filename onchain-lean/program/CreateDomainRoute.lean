import CreateDomainFlow
import LeanSVM.Verify.ConstructiveCpiFwd

namespace Program.CreateDomainRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateDomainFlow

def slots (i : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,accPtr i xs 4,accPtr i xs 5,
    accPtr i xs 6,accPtr i xs 7,accPtr i xs 8,OwnerPair.program i xs 10,OwnerPair.message i xs⟩

abbrev root (x : Slots) := Create.protocolRecord x.g x.cfg x.pid

def complete (x : Slots) (db ab vb lb : UInt8) : SolanaM Unit := do
  CreateDomainGate.check (AccountView.dataPtr x.mint) x.msg
  CreateDomainStore.saveDomain x.d (AccountView.keyPtr x.mint) (AccountView.keyPtr x.v) db vb ab
  CreateDomainStore.saveLedger x.l (AccountView.keyPtr x.d) lb

def execute (x : Slots) : SolanaM Unit := do
  root x
  let db ← dom x
  let ab ← CreateDomainFlow.authority x
  let vb ← CreateDomainFlow.vault x
  let lb ← CreateDomainFlow.ledger x
  complete x db ab vb lb

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s i xs 10) (count : xs.length = 9)
    (head : s.readU64 (OwnerPair.message i xs) = 0xa5dbea3ff765b77c) :
    Create.entry i s = execute (slots i xs) s := by
  have num : Input.numAccounts i s = .ok 9 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := ConstructiveCpiFwd.parse9_valid hv (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  unfold OwnerPair.message at head
  have domain : Create.domain i s = execute (slots i xs) s := by
    simp only [Create.domain,Bind.bind,SolanaM.bind,parse,beq_self_eq_true,ok,loadU64,rawLoadU64,
      UInt64.add_zero,head]
    simp only [execute,complete,CreateDomainGate.check,CreateDomainStore.saveDomain,
      CreateDomainStore.saveLedger,GovernRole.assoc]
    rfl
  rw [← domain]
  simp only [Create.entry,Bind.bind,SolanaM.bind,num,beq_self_eq_true,ite_true]
  cases Create.domain i s <;> rfl

theorem run (s post : SvmState) (x : Slots) :
    execute x s = .ok () post ↔
    ∃ t db u ab v vb w lb z, root x s = .ok () t ∧ Trace t u v w z x db ab vb lb ∧
      complete x db ab vb lb z = .ok () post := by
  simp only [execute,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨t,r,db,u,h,ab,v,k,vb,w,a,lb,z,c,p⟩
    exact ⟨t,db,u,ab,v,vb,w,lb,z,r,⟨h,k,a,c⟩,p⟩
  · rintro ⟨t,db,u,ab,v,vb,w,lb,z,r,⟨h,k,a,c⟩,p⟩
    exact ⟨t,r,db,u,h,ab,v,k,vb,w,a,lb,z,c,p⟩

end Program.CreateDomainRoute
