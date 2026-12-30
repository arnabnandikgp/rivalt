import LaneStartChildren

namespace Program.LaneStartFund
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartDebit LaneStartChildren
open LaneEndWire (set)
open LaneEndCounter (fits next)
variable {s t : SvmState} {m p n : Ptr} {ma pos : Raw}

def ready (ma : Raw) (n : Ptr) := allowed ma n ∧ count ma+1 < 2^16 ∧ fits ma 101

def outer (m p n : Ptr) : SolanaM Unit := do
  Owner.move (m+83) (p+45) n
  finish m

theorem exactProgram (ma pos n : Ptr) :
    LaneStart.fund ma pos n = outer (AccountView.dataPtr ma) (AccountView.dataPtr pos) n := rfl

def result (ma : Raw) (n : Ptr) := next (parent (debit ma n)) 101

variable (ms : ma.data.length = 1698)
include ms

theorem sameChildren (n : Ptr) : count (debit ma n) = count ma :=
  same ms n (by decide)

theorem sameSeq (n : Ptr) : fits (debit ma n) 101 ↔ fits ma 101 := by
  rw [fits,same ms n (by decide),fits]

theorem host (n : Ptr) :
    result ma n = set (set (debit ma n) 99 2 (count ma+1)) 101 8 (read ma.data 101 8+1) := by
  rw [result,next,revision (size ms n),same ms n (by decide),parent,sameChildren ms]

variable (im : OwnerDual.Both s s m p ma.data pos.data) (ps : pos.data.length = 157)
    (empty : read pos.data 45 8 = 0)
include im ps empty

theorem receipt :
    (ready ma n ∧ ∃ t, outer m p n s = .ok () t ∧
      OwnerDual.Both s t m p (result ma n).data (credit pos n).data) ∨
    (¬allowed ma n ∧ outer m p n s = .err 6009 s) ∨
    (allowed ma n ∧ 2^16 ≤ count ma+1 ∧ ∃ u, outer m p n s = .err 6011 u ∧
      OwnerDual.Both s u m p (debit ma n).data (credit pos n).data) ∨
    (allowed ma n ∧ count ma+1 < 2^16 ∧ ¬fits ma 101 ∧ ∃ u, outer m p n s = .err 6010 u ∧
      OwnerDual.Both s u m p (parent (debit ma n)).data (credit pos n).data) := by
  rcases LaneStartDebit.receipt (n:=n) im ms ps empty with ⟨yes,u,move,written⟩ | ⟨no,failed⟩
  · have eq : outer m p n s = finish m u := by simp only [outer,Bind.bind,SolanaM.bind,move]
    rw [eq]
    have child := LaneStartChildren.receipt written (size ms n)
    rw [sameChildren ms,sameSeq ms] at child
    rcases child with ⟨room,seq,t,hit,out⟩ | ⟨full,refuse⟩ | ⟨room,exhaust,err,partialWrite⟩
    · exact .inl ⟨⟨yes,room,seq⟩,t,hit,out⟩
    · exact .inr (.inr (.inl ⟨yes,full,u,refuse,written⟩))
    · exact .inr (.inr (.inr ⟨yes,room,exhaust,_,err,partialWrite⟩))
  · exact .inr (.inl ⟨no,by simp only [outer,Bind.bind,SolanaM.bind,failed]⟩)

theorem decision :
    (∃ t, outer m p n s = .ok () t) ↔ ready ma n := by
  rcases receipt (n:=n) ms im ps empty with ⟨ok,t,hit,_⟩ | ⟨no,err⟩ |
    ⟨_,full,u,err,_⟩ | ⟨_,_,no,u,err,_⟩
  · exact ⟨fun _ => ok,fun _ => ⟨t,hit⟩⟩
  · simp [err,ready,no]
  · simp [err,ready,show ¬count ma+1 < 2^16 by omega]
  · simp [err,ready,no]

end Program.LaneStartFund
