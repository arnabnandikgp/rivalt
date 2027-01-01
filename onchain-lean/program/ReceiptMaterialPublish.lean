import ReceiptMaterialBooks

namespace Program.ReceiptMaterialPublish
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalFields (Field piece readFour)
open ReceiptFinalHistorical
open ReceiptFinalMath
open ReceiptFinalInterval (byQty)
open SweepFeesEligible (load readByte requireStep)
open CollectSequence (bind)
open LaneEndSigns (wordNat)
open WideDivide (pack)
variable {x y z : Pair}
open ReceiptMaterialExposure
open ReceiptMaterialCash (amountWord dustWord wholeNat dustNat wholeLimit)
open FlatDefaultLimits (sequence)
open FlatDefaultRule (advances)
open SweepFeesMath (plus minus)
open FlatDefaultChain (Chain init)
open ReceiptMaterialRows (Rows changed)
open ReceiptMaterialSpace (Space ptr row)

open ReceiptMaterialEventInput (Sources)
open ReceiptMaterialStores (parent flat cleared)
open ReceiptMaterialBooks (cash ledger dustPosted)

def write (s : SvmState) (q : Slots) (b : Bundle) :=
  ReceiptMaterial.write q.ma q.ip q.ex q.l q.g q.res q.count
    (amountWord b) (dustWord b) (marked s q)

theorem retainedRows (im : Data s q msg b) (sp : Space q b)
    (a : allowed b) (ret : retained b) (yes : tail rt b) (before : Rows s t q b [7,5,4,3,2]) :
    ∃ u, ReceiptMaterialPlan.retain (dataPtr q.res) q.count (dustWord b) t = .ok () u ∧
      Rows s u q b (changed b) := by
  by_cases ex : b.extra = true
  · have size : b.res.raw.data.length = 100 := by
      unfold tail at yes
      split at yes
      · exact yes.2.2.2.2.1.2.1
      · simp [ex] at yes
    have bound : 8 < b.size := by simp [Bundle.size,ex]
    have source := before.frame.original sp 8 (im.res ex) (by decide) bound
    obtain ⟨u,step,out⟩ := dustPosted source.image size a ret ex im.count
    rw [changed,ite_eq_left ex]
    exact ⟨u,step,before.add sp 8 out bound⟩
  · have n := mt (ReceiptMaterialInput.nine im.count).mp ex
    rw [ReceiptMaterialPlan.retain,ite_eq_right (mt beq_iff_eq.mp n),changed,ite_eq_right ex]
    exact ⟨_,rfl,before⟩

theorem written (im : Data s q msg b) (w : Width b) (ok : valid b)
    (sp : Space q b) (a : allowed b) (ret : retained b) (yes : tail rt b) (r : released b) :
    ∃ u, write s q b s = .ok () u ∧ Rows s u q b (changed b) := by
  have := ReceiptMaterialInput.bounds b
  have start := ReceiptMaterialRows.initial s q b
  obtain ⟨_,o1,h1⟩ := parent im.ma.bytes w a ret r im.count
  have first := start.add sp 2 h1 (by omega)
  have position := first.frame.original sp 3 im.ip (by decide) (by omega)
  obtain ⟨_,o2,h2⟩ := flat position.image w a ret r im.count
  have second := first.add sp 3 h2 (by omega)
  have witness := second.frame.original sp 4 im.ex (by decide) (by omega)
  obtain ⟨_,o3,h3⟩ := cleared witness.image w r
  have third := second.add sp 4 h3 (by omega)
  have pool := third.frame.original sp 5 im.l (by decide) (by omega)
  obtain ⟨_,o4,h4⟩ := cash pool.image w a ret r
  have fourth := third.add sp 5 h4 (by omega)
  have progress := fourth.frame.original sp 7 im.g (by decide) (by omega)
  obtain ⟨_,o5,h5⟩ := ledger im w ok a r progress.image
  have fifth := fourth.add sp 7 h5 (by omega)
  obtain ⟨u,o6,h6⟩ := retainedRows im sp a ret yes fifth
  refine ⟨u,?_,h6⟩
  rw [write,ReceiptMaterial.write]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  exact o6

theorem ready (im : Data s q msg b) (sp : Space q b) (h : Rows s t q b (changed b)) :
    Sources t q b := by
  have := ReceiptMaterialInput.bounds b
  exact ⟨h.frame.key sp 3 im.ip (by omega),h.frame.key sp 6 im.r (by omega),
    h.frame.original sp 6 im.r (by unfold changed;split <;> decide) (by omega),
    h.source 4 im.ex (by unfold changed;split <;> decide),
    h.source 7 im.g (by unfold changed;split <;> decide)⟩

end Program.ReceiptMaterialPublish
