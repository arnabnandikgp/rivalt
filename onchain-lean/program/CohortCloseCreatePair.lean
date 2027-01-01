import CohortCloseCreateHeader

namespace Program.CohortCloseCreatePair
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CohortCloseCreateRule
open MarketReservesPay (Valid)
open MarketReservesFrame (Window)
open AccountView (dataPtr ownerPtr)
variable {s t u v w : SvmState} {rt : StartRule.Runtime}
variable {q : Slots} {b : Roles} {msg : Bytes} {rb gb : UInt8}

open CohortCloseCreateHeader (Saved allocated written)

theorem bind (q : Slots) :
    issue q s = .ok () t ↔
    ∃ rb u gb v, receipt q s = .ok rb u ∧ progress q u = .ok gb v ∧
      CohortCloseCreate.headers q.receipt q.progress rb gb v = .ok () t := by
  simp only [issue,CohortCloseCreate.pair,bind_ok_iff,receipt,progress]
  constructor
  · rintro ⟨rb,u,one,gb,v,two,last⟩
    exact ⟨rb,u,gb,v,one,two,last⟩
  · rintro ⟨rb,u,gb,v,one,two,last⟩
    exact ⟨rb,u,one,gb,v,two,last⟩

theorem finish (lay : Layout q) (paid : Paid s u v q rt b) (post : Saved v t q rt b rb gb) :
    Written s t q rt b rb gb := by
  obtain ⟨w,c1,c2⟩ := post.writes
  have start := lay.payer
  have first := lay.first
  have second := lay.second
  have ra := lay.receipt.owner
  have ga := lay.progress.owner
  have rd := lay.receipt.data
  have gd := lay.progress.data
  have level := paid.first.2.stack
  have window : Window v t 0 (dataPtr q.receipt).toNat :=
    (Window.chunk c1 (.inl (by omega))).join (Window.chunk c2 (.inl (by omega)))
  refine ⟨post.receipt,post.progress,?_,?_,?_,?_,?_⟩
  · exact (congrArg UInt64.toNat (window.word (p:=q.payer+ABI.accLamportsOffset)
      (by omega) (by omega) (Nat.le_of_lt (UInt64.toNat_lt _)))).trans paid.remaining
  · rintro j high ⟨a,d⟩
    have away : ¬inSpanNat (ownerPtr q.receipt) (48+370) j ∧
        ¬inSpanNat (ownerPtr q.progress) (48+103) j := ⟨a.2,d.2⟩
    unfold inSpanNat at away
    rw [c2.frame _ (by unfold inSpanNat;omega),c1.frame _ (by unfold inSpanNat;omega),
      paid.second.2.keep j (by omega) d,paid.first.2.keep j high a]
  · rw [c2.level,c1.level]
    exact Nat.le_trans paid.second.2.stack level
  · have trace := c2.write.quiet.trans c1.write.quiet
    exact (congrArg (fun tr => tr.2.2.1) trace).trans (paid.second.2.logs.trans paid.first.2.logs)
  · exact post.rent.trans (paid.second.2.schedule.trans paid.first.2.schedule)

variable (bank : Bank s q rt msg b) (lay : Layout q) (ok : Valid b.payer b.sys)
include bank lay ok

theorem accepted (step : issue q s = .ok () t) :
    ∃ rb gb, Permit rt msg b rb gb ∧ Written s t q rt b rb gb := by
  obtain ⟨rb,u,gb,v,one,two,last⟩ := (bind q).mp step
  obtain ⟨permit,paid⟩ := CohortCloseCreatePaid.applied bank ok one two
  obtain ⟨w,head,post⟩ := written (allocated bank.base lay paid) lay rb gb
  rw [head] at last
  cases last
  exact ⟨rb,gb,permit,finish lay paid post⟩

theorem possible (permit : Permit rt msg b rb gb) :
    ∃ t, issue q s = .ok () t ∧ Written s t q rt b rb gb := by
  obtain ⟨u,v,one,two⟩ := CohortCloseCreatePaid.possible bank ok permit
  have paid := (CohortCloseCreatePaid.applied bank ok one two).2
  obtain ⟨t,head,post⟩ := written (allocated bank.base lay paid) lay rb gb
  exact ⟨t,(bind q).mpr ⟨rb,u,gb,v,one,two,head⟩,finish lay paid post⟩

theorem complete : (∃ t, issue q s = .ok () t) ↔ ∃ rb gb, Permit rt msg b rb gb := by
  constructor
  · rintro ⟨t,step⟩
    obtain ⟨rb,gb,h,_⟩ := accepted bank lay ok step
    exact ⟨rb,gb,h⟩
  · rintro ⟨rb,gb,h⟩
    obtain ⟨t,step,_⟩ := possible bank lay ok h
    exact ⟨t,step⟩

end Program.CohortCloseCreatePair
