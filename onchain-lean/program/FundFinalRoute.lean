import FundFinalAdmission

namespace Program.FundFinalRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck FundFinalAdmission

abbrev tag : Bytes := [129,81,184,191,58,224,149,90]

def slots (i : Ptr) (xs : List SerializedAccSpec) (size : Ptr := 16) : Slots :=
  ⟨accPtr i xs 0,accPtr i xs 1,accPtr i xs 2,accPtr i xs 3,accPtr i xs 4,
    OwnerPair.message i xs,OwnerPair.program i xs size⟩

abbrev step (p : Slots) := Fund.finish (AccountView.dataPtr p.m) (AccountView.dataPtr p.a)
  (AccountView.dataPtr p.f) (AccountView.dataPtr p.x)

def execute (p : Slots) : SolanaM Unit := do
  FundFinalAdmission.admit p
  step p (← loadU64 p.msg 8)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {ix : Bytes}
    (hv : ValidSerializedInput s i xs 16) (count : xs.length = 5) (len : ix.length = 16)
    (sel : ix.take 8 = tag) (im : BytesAt s (OwnerPair.message i xs) ix) :
    Fund.entry i s = execute (slots i xs) s := by
  have num : Input.numAccounts i s = .ok 5 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,count]
    rfl
  have parse := hv.parse5_valid (by omega)
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  have head : s.readU64 (OwnerPair.message i xs) = 0x5a95e03abfb85181 :=
    (AccountImage.tagEq im (by omega) _).mpr sel
  unfold OwnerPair.message at head
  have parts (p : Slots) :
      execute p = (do
        dom p
        Create.marketRecord p.m p.pid
        requireKeyEq (AccountView.dataPtr p.m+10) (AccountView.keyPtr p.d)
        snapshot p
        records p
        requireWritable p.a
        requireWritable p.f
        step p (← loadU64 p.msg 8) : SolanaM Unit) := by
    simp only [execute,FundFinalAdmission.admit,marketOp,writes,GovernRole.assoc]
  rw [parts]
  simp only [Fund.entry,Bind.bind,SolanaM.bind,num,parse,ok,loadU64,rawLoadU64,
    show ((5:UInt64) == 8) = false by decide,Bool.false_eq_true,ite_false,
    UInt64.add_zero,head,beq_self_eq_true]
  rfl

theorem splitRun (s t : SvmState) (p : Slots) :
    execute p s = .ok () t ↔ ∃ u, FundFinalAdmission.admit p s = .ok () u ∧
      step p (u.readU64 (p.msg+8)) u = .ok () t := by
  rw [execute,bind_ok_iff,OwnerContext.one];rfl

end Program.FundFinalRoute
