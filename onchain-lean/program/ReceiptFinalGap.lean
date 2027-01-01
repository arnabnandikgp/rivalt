import ReceiptFinalSigned

namespace Program.ReceiptFinalGap
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
open ReceiptFinalRights (Conserved)
open ReceiptFinalBank (Bank)
open ReceiptFinalEffect (Written)
open ReceiptFinalWire (slots)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {rows : List Row} {b z : Bundle}

/-- A refund increases physical insurance and the funded balance by
the same amount. Both surplus and deficit are preserved exactly. -/
theorem gap (h : Conserved b z) :
    (source z : Int) - funded z = (source b : Int) - funded b ∧
    (funded z ≤ source z ↔ funded b ≤ source b) ∧
    funded z - source z = funded b - source b := by
  rw [h.money.source,h.money.funded]
  omega

theorem committed (h : Bank s p len xs rt rows) (op : ReceiptFinal.entry p s = .ok () t) :
    ∃ b : Bundle, rows = b.list ∧ Written s t (slots p len xs) b ∧
      Conserved b (result b) ∧
      (source (result b) : Int) - funded (result b) = (source b : Int) - funded b ∧
      (funded (result b) ≤ source (result b) ↔ funded b ≤ source b) ∧
      funded (result b) - source (result b) = funded b - source b := by
  obtain ⟨b,rfl,_,_,effect,ok⟩ := ReceiptFinalSigned.accepted h op
  exact ⟨b,rfl,effect,ok,gap ok⟩

end Program.ReceiptFinalGap
