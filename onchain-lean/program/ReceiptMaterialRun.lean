import ReceiptMaterialPublish
import ReceiptMaterialOffer
import ReceiptMaterialEvent
import FundSpec

namespace Program.ReceiptMaterialRun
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

open ReceiptMaterialExposure
open ReceiptMaterialCash (amountWord dustWord wholeNat dustNat wholeLimit)
open FlatDefaultLimits (sequence)
open FlatDefaultRule (advances)
open SweepFeesMath (plus minus)
open FlatDefaultChain (Chain init)
open ReceiptMaterialRows (Rows changed)
open ReceiptMaterialSpace (Space ptr row)

open ReceiptMaterialOffer (finish)
open GovernEmit (Emits)

structure Effect (s z : SvmState) (q : Slots) (b : Bundle) : Prop where
  steps : ∃ u t, Rows s u q b (changed b) ∧ Emits u t (removed b) ∧ Emits t z (settled b) ∧
    t.stackSp.toNat ≤ u.stackSp.toNat

theorem issue (im : Data s q msg b) (w : Width b) (sp : Space q b) (depth : 432 ≤ s.stackSp.toNat)
    (ok : valid b) (yes : tail rt b) (a : allowed b) (ret : retained b) (r : released b) :
    ∃ z, finish s q b s = .ok () z ∧ Effect s z q b := by
  have o1 := (ReceiptMaterialAdmit.checked im w a ret).mpr ⟨r,rfl⟩
  obtain ⟨u,o2,rows⟩ := ReceiptMaterialPublish.written im w ok sp a ret yes r
  have src := ReceiptMaterialPublish.ready im sp rows
  have args := ReceiptMaterialProgress.args im w ok a.1
  have d : 432 ≤ u.stackSp.toNat := by rw [rows.level];exact depth
  obtain ⟨t,z,o3,o4,ev1,ev2⟩ := ReceiptMaterialEvent.logged src w a r args d
  have low : (184 : Ptr).toNat ≤ u.stackSp.toNat := by change 184 ≤ _;omega
  have le : t.stackSp.toNat ≤ u.stackSp.toNat := by
    rw [ReceiptMaterialEventDepth.depth (q:=q) o3,u64_sub_toNat_noWrap low];omega
  refine ⟨z,?_,⟨u,t,rows,ev1,ev2,le⟩⟩
  rw [finish,ReceiptMaterial.issue]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  exact o4

theorem receipt (im : Data s q msg b) (w : Width b) (sp : Space q b) (depth : 432 ≤ s.stackSp.toNat)
    (ok : valid b) (yes : tail rt b) (a : allowed b) (ret : retained b) :
    FundSpec.Spec s (finish s q b) (released b) (fun z => Effect s z q b) := by
  constructor
  · intro r
    obtain ⟨z,hit,_⟩ := issue im w sp depth ok yes a ret r
    exact ⟨z,hit⟩
  · intro z op
    have start := op
    rw [finish,ReceiptMaterial.issue,bind_ok_iff,OwnerContext.one] at start
    obtain ⟨_,test,_⟩ := start
    have r := ((ReceiptMaterialAdmit.checked im w a ret).mp test).1
    obtain ⟨_,exactRun,effect⟩ := issue im w sp depth ok yes a ret r
    rw [exactRun] at op
    cases op
    exact ⟨r,effect⟩

end Program.ReceiptMaterialRun
