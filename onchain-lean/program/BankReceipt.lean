import BankScope

namespace Program.BankReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankCalls

/-! The actual byte readback supplies every result account. The trace
covers logs, inner calls, return data, allocation and clock fields. -/
structure Receipt (s t : SvmState) (p : Ptr) (a d : SerializedAccSpec) (len : Ptr) (r : Runtime) : Prop where
  frame : BankPreserve.Preserved s t p a d len
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s
  host : Membership.dispatch r (clock s) (message s p [a,d] len)
    [first s p a d,second s p a d] = some ([first t p a d,second t p a d],[])
  revision : (word (second t p a d) 101).toNat = (word (second s p a d) 101).toNat+1
  sameCash : word (second t p a d) 83 = word (second s p a d) 83
  sameExposure : OwnerBook.exposure (second t p a d) = OwnerBook.exposure (second s p a d)

variable (h : Context s p a d len r)
include h

theorem readback (op : Owner.entry p s = .ok () t) : Receipt s t p a d len r := by
  obtain ⟨one,two,size,_,_,routes⟩ := BankCalls.committed h op
  have link := invocation h one two size
  rcases routes with ⟨rfl,tag,_⟩ | ⟨rfl,tag,_⟩
  · obtain ⟨post,retired,_,inc,_,_,_,book,trace⟩ := BankRetire.closed link tag op
    have dispatch := (OwnerContract.retire_iff _ (clock s) _ _ _).mpr retired
    refine ⟨post,trace,?_,inc,book.2.2,book.2.1⟩
    rw [tag]
    exact dispatch
  · obtain ⟨post,delegated,inc,_,_,_,book,trace⟩ :=
      BankReadback.delegation (now := clock s) link tag rfl op
    have size := (inputs link).1.length
    have dispatch := (OwnerContract.delegate_iff _ _ _ _ _ _ tag size).mpr delegated
    exact ⟨post,trace,dispatch,inc,book.2.2,book.2.1⟩

theorem complete :
    (Admitted s p a d len r ↔
      ∃ out, Owner.entry p s = .ok () out ∧ Receipt s out p a d len r) ∧
    (¬ Admitted s p a d len r ↔
      ∃ code scratch, Owner.entry p s = .err code scratch ∧ OwnerReceipt.visible s (Owner.entry p s) = s) := by
  refine ⟨⟨?_,?_⟩,BankCalls.refused h⟩
  · intro yes
    obtain ⟨out,op⟩ := (decision h).mpr yes
    exact ⟨out,op,readback h op⟩
  · rintro ⟨_,ok,_⟩
    exact BankCalls.committed h ok

theorem financial :
    let out := OwnerReceipt.visible s (Owner.entry p s)
    first out p a d = first s p a d ∧
    word (second out p a d) 83 = word (second s p a d) 83 ∧
    OwnerBook.exposure (second out p a d) = OwnerBook.exposure (second s p a d) := by
  cases op : Owner.entry p s with
  | ok u t =>
    cases u
    have eq := readback h op
    exact ⟨eq.frame.owner,eq.sameCash,eq.sameExposure⟩
  | err => exact ⟨rfl,rfl,rfl⟩

end Program.BankReceipt
