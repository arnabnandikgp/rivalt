import PlacementOutputEq
import PlacementPersisted

namespace Program.PlacementIndividualOutput
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts OwnerImage
open PlaceWritten (Sources)

variable {s : SvmState} {p ix m r x : Ptr} {msg data : Bytes}
    {margin financial signer : Key}

/-- Individual replacement retains the unused suffix of the prior row. -/
def image (data msg : Bytes) (margin financial signer : Key)
    (id gen rev risk : Ptr) (bump : UInt8) :=
  PlaceSaved.stored false data (PlaceLayout.placed msg margin financial signer id gen rev risk bump)

theorem persist (src : Sources s p m (r+10) x ix margin financial signer msg)
    (order : FundBuffer.Source s p data) (size : data.length = 390)
    (above : 0x400000000 ≤ p.toNat) (fmt : PlaceShape.Format msg false)
    (policy : PlaceTerms.Policy msg) (room : 232 ≤ s.stackSp.toNat)
    (id gen rev risk total : Ptr) (bump : UInt8) :
    ∃ t, PlacementOutput.write p ix m r x id gen rev risk total bump false s = .ok () t ∧
      PlaceReceipt.Result s t p (image data msg margin financial signer id gen rev risk bump)
        (201+PlaceShape.rows msg*44) total := by
  have after : p.toNat+data.length ≤ ix.toNat := by rw [size];exact src.after
  rw [PlacementOutputEq.same (packed := false) src order size after above fmt policy]
  exact PlacementPersisted.individual src order size fmt policy room id gen rev risk total bump

theorem length (size : data.length = 390) (fmt : PlaceShape.Format msg false)
    (policy : PlaceTerms.Policy msg) (margin financial signer : Key)
    (id gen rev risk : Ptr) (bump : UInt8) :
    (image data msg margin financial signer id gen rev risk bump).length = 390 := by
  have small := (PlaceLayout.count policy).2
  simp only [image,PlaceSaved.stored,Bool.false_eq_true,ite_false,List.length_append,List.length_drop,
    PlaceLayout.widthOf fmt,size]
  omega

end Program.PlacementIndividualOutput
