import ReceiptMaterialHeader
import ReceiptMaterialParents
import ReceiptMaterialHistory
import ReceiptMaterialResidual
import AdlPermitGuard

namespace Program.ReceiptMaterialPrepare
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
open GovernInput (Frame)
open GovernCheck (Spec combine asSpec)

open ReceiptMaterialParents (first target baseChecked sourceChecked)
open ReceiptMaterialHistory (proof)
open ReceiptMaterialView (Views)

def leg (q : Slots) := AdlPermitWitness.checkLeg (dataPtr q.ip)
def used (b : Bundle) := CollectPosition.used (CollectLeg.size (word b.ip.raw 57))
def total (b : Bundle) := 840 + (used b + ReceiptMaterialResidual.spent b)

theorem bound (b : Bundle) : total b ≤ 1016 := by
  unfold total used CollectPosition.used ReceiptMaterialResidual.spent
  split <;> split <;> decide

theorem checkedLeg (im : Data s q msg b) (w : Width b) (room : 48 ≤ s.stackSp.toNat) :
    Spec s (leg q s) (used b) (valid b) := by
  have ok := AdlPermitGuard.legCheck (ip:=b.ip.raw) im.ip.bytes w.ip im.ip.above room
  have eq : s.readU64 (dataPtr q.ip+57) = word b.ip.raw 57 :=
    OwnerRead.wordAt im.ip.bytes 57 (by have := w.ip;omega)
  rw [LaneCashLeg.spent,eq] at ok
  exact ok

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  base : ReceiptMaterialParents.BaseService s q rt b
  accounts : ∀ t, first q s = .ok () t → ReceiptMaterialParents.AccountService t q rt b
  history : ∀ t u, first q s = .ok () t → target q t = .ok () u → ReceiptMaterialHistory.Service u q rt b
  tail : ∀ t u v y, first q s = .ok () t → target q t = .ok () u → proof q u = .ok () v →
    leg q v = .ok () y → ReceiptMaterialResidual.Service y q rt b

theorem parts : ReceiptMaterialWire.init q = (do
    ReceiptMaterialHeader.read q
    first q
    target q
    proof q
    leg q
    ReceiptMaterialResidual.run q : SolanaM Unit) := by
  simp only [ReceiptMaterialWire.init,ReceiptMaterialAccounts.prepare,ReceiptMaterialHeader.read,
    ReceiptMaterialInput.identify,first,target,proof,leg,ReceiptMaterialResidual.run,GovernRole.assoc]
  rfl

theorem prepared (im : ReceiptMaterialInput.Images s q rt b) (data : Data s q msg b)
    (view : Views s q rt b) (service : header rt b → Service s q rt b)
    (room : 1016 ≤ s.stackSp.toNat) :
    Spec s (ReceiptMaterialWire.init q s) (total b) (setup rt b) := by
  rw [parts]
  unfold setup
  rw [← Nat.zero_add (total b)]
  refine combine (a:=0) (b:=total b) (asSpec (fun _ => ReceiptMaterialHeader.all im)) ?_
  intro t op _
  obtain ⟨hd,rfl⟩ := (ReceiptMaterialHeader.all im).mp op
  have svc := service hd
  have w := ReceiptMaterialData.width hd
  let rest := used b + ReceiptMaterialResidual.spent b
  rw [show total b = 176+(312+(352+rest)) by unfold total rest;omega]
  refine combine (b:=312+(352+rest)) (baseChecked data w svc.base (by omega)) ?_
  intro u a fr
  have l1 := fr.level
  refine combine (b:=352+rest) (sourceChecked (data.later fr) w (svc.accounts u a) (by omega)) ?_
  intro v c fv
  have l2 := fv.level
  have fi := GovernInput.compose fr fv
  refine combine (b:=rest) (ReceiptMaterialHistory.checked (data.later fi) w
    (svc.history u v a c) (by omega)) ?_
  intro z d fz
  have f := GovernInput.compose fi fz
  have l3 := f.level
  refine combine (b:=ReceiptMaterialResidual.spent b) (checkedLeg (data.later f) w (by omega)) ?_
  intro y e fy
  have full := GovernInput.compose f fy
  have level := full.level
  have use : used b ≤ 48 := by unfold used CollectPosition.used;split <;> decide
  exact ReceiptMaterialResidual.resultSpec (data.later full) w (view.later full)
    (svc.tail u v z y a c d e) (by omega)

end Program.ReceiptMaterialPrepare
