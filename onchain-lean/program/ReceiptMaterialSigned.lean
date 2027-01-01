import ReceiptMaterialEffect
import ReceiptMaterialDecision
import ReceiptMaterialRights

namespace Program.ReceiptMaterialSigned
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
open BankWire (message)
open ReceiptMaterialWire (enter)
open GovernProof (Success)
open ReceiptMaterialDecision (rowsOf attempted projected)
open ReceiptMaterialBank (Bank checked start)
open ReceiptMaterialRun (receipt)
open ReceiptMaterialEffect (Written)
open ReceiptMaterialRights (Conserved)

variable (h : Bank s p len xs rt rows)
include h

/-- From the serialized invocation to the exact member, its new progress
and both committed events. A trader gets a residual row, a lane does not. -/
theorem applied (op : ReceiptMaterial.entry p s = .ok () t) :
    ∃ b : Bundle, rows = b.list ∧ ReceiptMaterialRule.unpack rows = some b ∧
      accept rt (message s p xs len) b ∧ Written s t (slots p len xs) b := by
  obtain ⟨sel,lo,hi,u,initial,run⟩ := (enter h.wire.bank).mp op
  have count := h.wire.count
  obtain ⟨b,rfl,dec⟩ := rowsOf (rows:=rows) (by omega) (by omega)
  have ready := checked h sel initial
  obtain ⟨d,st⟩ := ready.accepted
  have ok := st.2.2.2.2.1
  have yes := st.2.2.2.2.2
  have w := ReceiptMaterialData.width st.1
  obtain ⟨a,ret,paid⟩ := (ReceiptMaterialOffer.checked ready.data w ok yes).mp run
  obtain ⟨r,effect⟩ := (receipt ready.data w ready.space ready.depth ok yes a ret).committed paid
  exact ⟨b,rfl,dec,⟨sel,d,st,a,ret,r⟩,ReceiptMaterialEffect.observed ready.frame ready.data effect⟩

theorem complete : Success (ReceiptMaterial.entry p s) ↔
    ∃ out ev, attempt rt (message s p xs len) rows = some (out,ev) := by
  constructor
  · rintro ⟨_,op⟩
    obtain ⟨b,rfl,dec,yes,_⟩ := applied h op
    exact ⟨_,_,(attempted dec).mpr ⟨yes,rfl,rfl⟩⟩
  · rintro ⟨out,ev,op⟩
    obtain ⟨b,rfl,⟨sel,d,st,a,ret,r⟩,_⟩ := projected op
    obtain ⟨u,init,ready⟩ := start h sel ⟨d,st⟩
    have ok := st.2.2.2.2.1
    have yes := st.2.2.2.2.2
    have w := ReceiptMaterialData.width st.1
    obtain ⟨t,run⟩ := (receipt ready.data w ready.space ready.depth ok yes a ret).complete r
    have count := ReceiptMaterialInput.count h.wire
    have bound := ReceiptMaterialInput.bounds b
    exact ⟨t,(enter h.wire.bank).mpr ⟨sel,by omega,by omega,u,init,
      (ReceiptMaterialOffer.checked ready.data w ok yes).mpr ⟨a,ret,run⟩⟩⟩

/-- A declined step returns an error with the complete original visible caller state. -/
theorem refused : attempt rt (message s p xs len) rows = none ↔
    ∃ code st, ReceiptMaterial.entry p s = .err code st ∧
      OwnerReceipt.visible s (ReceiptMaterial.entry p s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,_,hit⟩ := (complete h).mp ok
    rw [no] at hit;contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : attempt rt (message s p xs len) rows with
    | none => rfl
    | some pair =>
      obtain ⟨out,ev⟩ := pair
      obtain ⟨_,hit⟩ := (complete h).mpr ⟨out,ev,step⟩
      rw [err] at hit;contradiction

theorem accepted (op : ReceiptMaterial.entry p s = .ok () t) :
    ∃ b : Bundle, rows = b.list ∧
      attempt rt (message s p xs len) rows = some ((result b).list,[removed b,settled b]) ∧
      accept rt (message s p xs len) b ∧
      Written s t (slots p len xs) b ∧ Conserved b (result b) := by
  obtain ⟨b,rfl,dec,yes,output⟩ := applied h op
  exact ⟨b,rfl,(attempted dec).mpr ⟨yes,rfl,rfl⟩,yes,output,ReceiptMaterialRights.conserved yes⟩

end Program.ReceiptMaterialSigned
