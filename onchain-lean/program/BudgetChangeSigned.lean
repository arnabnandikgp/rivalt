import BudgetChangeBank

namespace Program.BudgetChangeSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr)
open CollectSequence (bind refused)
open BankWire (message)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

open BudgetChangeBank (Bank Written)
open BudgetChangeRoute (call dispatch)
open GovernProof (Success)

variable (bank : Bank s p len xs rt rows)
include bank

theorem applied (op : BudgetChange.entry p s = .ok () t) :
    ∃ g c m b, rows = [g,c,m,b] ∧ accept rt (message s p xs len) g c m b ∧
      Written s t (dataPtr (accPtr p xs 3)) b.raw.data (message s p xs len) := by
  have h := bank.input.bank
  have size : 4 ≤ xs.length := by
    apply Classical.byContradiction
    intro bad
    rw [BudgetChangeRoute.small h.wire (Nat.lt_of_not_ge bad)] at op
    contradiction
  rw [dispatch h.wire h.low size] at op
  split at op
  · rename_i sel
    have sz := bank.input.count
    match rows with
    | [] | [_] | [_,_] | [_,_,_] =>
      simp at sz;omega
    | g::c::m::b::tail =>
      rw [call,bind_ok_iff,OwnerContext.one] at op
      obtain ⟨u,head,body⟩ := op
      obtain ⟨diff,yes,rfl⟩ := (BudgetChangeHeader.check bank.input).mp head
      obtain ⟨_,_,auth,count,wide,ok,_,wr⟩ := BudgetChangeBank.changed bank sel diff yes body
      have num := congrArg UInt64.toNat count
      rw [MakerRoute.countEq h.wire,show (4:Ptr).toNat = 4 by rfl] at num
      have empty : tail = [] := by
        apply List.eq_nil_of_length_eq_zero
        simp only [List.length_cons] at sz;omega
      exact ⟨g,c,m,b,by rw [empty],⟨sel,diff,yes,auth,wide,ok⟩,wr⟩
  · contradiction

theorem complete : Success (BudgetChange.entry p s) ↔
    ∃ out, commit rt (message s p xs len) rows = some out := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨g,c,m,b,rfl,yes,_⟩ := applied bank op
    exact ⟨_,requested.mpr ⟨yes,rfl⟩⟩
  · rintro ⟨out,step⟩
    obtain ⟨g,c,m,b,rfl,yes,_⟩ := shape step
    have h := bank.input.bank
    rw [dispatch h.wire h.low (StartInput.many bank.input),ite_eq_left yes.1,call,
      bind ((BudgetChangeHeader.check bank.input).mpr ⟨yes.2.1,yes.2.2.1,rfl⟩)]
    exact BudgetChangeBank.accepts bank yes

theorem refused : commit rt (message s p xs len) rows = none ↔
    ∃ code st, BudgetChange.entry p s = .err code st ∧
      OwnerReceipt.visible s (BudgetChange.entry p s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,hit⟩ := (complete bank).mp ok
    rw [no] at hit;contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : commit rt (message s p xs len) rows with
    | none => rfl
    | some out =>
      obtain ⟨_,hit⟩ := (complete bank).mpr ⟨out,step⟩
      rw [err] at hit;contradiction

end Program.BudgetChangeSigned
