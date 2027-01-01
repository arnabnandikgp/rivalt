import BudgetChangeRead

namespace Program.BudgetChangeJournal
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CollectSequence (refused)
open BankWire (message)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

open BudgetChangeBank (Bank)
open BudgetChangeRead (output)
open BudgetChangeSigned (applied refused)

variable (bank : Bank s p len xs rt rows)
include bank

/-- Successful output comes from reading all four records again, including
each lamport word. No accounting identity is a premise of this theorem. -/
theorem committed (op : BudgetChange.entry p s = .ok () t) :
    commit rt (message s p xs len) rows = some (output t p xs) ∧
    (output t p xs).map OrderRule.Row.funds = rows.map OrderRule.Row.funds ∧
    traceOf t = traceOf s := by
  obtain ⟨g,c,m,b,rfl,yes,wr⟩ := applied bank op
  rw [BudgetChangeRead.readback bank.input yes.2.1 wr]
  exact ⟨requested.mpr ⟨yes,rfl⟩,rfl,wr.quiet⟩

/-- For a refusal, neither the committed balance sheet nor the modeled
bank state contains provisional writes. -/
theorem journal :
    match BudgetChange.entry p s with
    | .ok _ t => commit rt (message s p xs len) rows = some (output t p xs)
    | .err _ _ => (commit rt (message s p xs len) rows).getD rows = rows ∧
        OwnerReceipt.visible s (BudgetChange.entry p s) = s := by
  cases op : BudgetChange.entry p s with
  | ok a t => exact (committed bank op).1
  | err code z =>
    have no := (refused bank).mpr ⟨code,z,op,by rw [op];rfl⟩
    simp [no,OwnerReceipt.visible]

/-- The runtime records one assigned total. A reconciled list of commitments
is only needed for this interpretation of that total, never for admission. -/
theorem exclusive (op : BudgetChange.entry p s = .ok () t) :
    ∃ g c m b, rows = [g,c,m,b] ∧
      let data := (BudgetChangeRead.row t p xs 3).raw.data
      let msg := message s p xs len
      Wire.read data 42 8 = limit msg ∧ Wire.read data 50 2 = stress msg ∧
      revision data = revision b.raw.data + 1 ∧ sequence data = sequence b.raw.data + 1 ∧
      assigned data = assigned b.raw.data ∧
      ∀ commitments : List Nat, commitments.sum = assigned b.raw.data →
        commitments.sum = assigned data ∧ commitments.sum ≤ Wire.read data 42 8 ∧
        Wire.read data 42 8 - commitments.sum = limit msg - assigned b.raw.data := by
  obtain ⟨g,c,m,b,rfl,yes,wr⟩ := applied bank op
  have out := BudgetChangeRead.readback bank.input yes.2.1 wr
  have eq : (BudgetChangeRead.row t p xs 3).raw.data = updated b.raw.data (message s p xs len) := by
    simp only [output,result,List.cons.injEq] at out
    rw [out.2.2.2.1]
  refine ⟨g,c,m,b,rfl,?_⟩
  rw [eq]
  exact ⟨wr.fields.maximum,wr.fields.stress,wr.fields.revision,wr.fields.sequence,wr.fields.assigned,
    BudgetChangeFields.exclusive yes.2.2.1.2.2.2.1.2.1 yes.2.2.2.2.2⟩

end Program.BudgetChangeJournal
