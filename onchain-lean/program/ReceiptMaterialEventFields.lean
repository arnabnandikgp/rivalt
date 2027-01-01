import ReceiptMaterialEventInput
import ReceiptMaterialRightsRetire

namespace Program.ReceiptMaterialEventFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open ReceiptMaterialRule ReceiptMaterialWire
open AccountView (dataPtr)
open WideDivide (pack)
open ReceiptMaterialData (Width)
open FundBuffer (Source)
open FlatDefaultRule (advance)
open ReceiptFinalHistorical (remaining)
open FlatDefaultEventInput (encoded)
open ReceiptMaterialEventInput (Sources)
variable {s : SvmState} {b : Bundle} {q : Slots}

theorem generation (src : Sources s q b) (w : Width b) (room : released b) :
    Source s (dataPtr q.ex+108) (advance b.ex 108) := by
  have r := ReceiptMaterialRightsRetire.record w room
  exact encoded src.record 108 8 (by rw [r.size];have := w.ex;omega) r.sequence

theorem progression (src : Sources s q b) (w : Width b) (ok : allowed b) (room : released b) :
    Source s (dataPtr q.g+46) (encode 16 (pack (after b))) ∧
    Source s (dataPtr q.g+42) (encode 4 (remaining b.g - 1)) ∧
    Source s (dataPtr q.g+95) (advance b.g 95) := by
  have p := ReceiptMaterialRightsPost.post w ok room
  have sz := w.g
  exact ⟨encoded src.progress 46 16 (by rw [p.size];omega) p.net,
    encoded src.progress 42 4 (by rw [p.size];omega) p.count,
    encoded src.progress 95 8 (by rw [p.size];omega) p.sequence⟩

end Program.ReceiptMaterialEventFields
