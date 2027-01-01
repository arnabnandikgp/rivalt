import ReceiptMaterialPrepare
import ReceiptMaterialSpace

namespace Program.ReceiptMaterialBank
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
open GovernInput (Frame)
open StartInput (Input)
open BankWire (message)
open ReceiptMaterialSpace (Space)
open ReceiptMaterialWire (init run)
open ReceiptMaterialData (Data Width inputs)
open ReceiptMaterialInput (images initial)
open ReceiptMaterialPrepare (prepared)

/-- Use canonical address services only for reached requests. No clock or caller signer is needed. -/
structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) : Prop where
  wire : Input s p len xs rt rows
  depth : 1448 ≤ s.stackSp.toNat
  high : s.stackSp.toNat ≤ STACK_MEM_HI.toNat
  address : ∀ b : Bundle, rows = b.list → selected (message s p xs len) → distinct b = true →
    header rt b → ReceiptMaterialPrepare.Service s (slots p len xs) rt b
abbrev Setup (rt : Runtime) (b : Bundle) := distinct b = true ∧ setup rt b

structure Prepared (s t : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle) : Prop where
  accepted : Setup rt b
  frame : Frame s t (ReceiptMaterialPrepare.total b)
  space : Space q b
  data : Data t q msg b
  depth : 432 ≤ t.stackSp.toNat
  high : t.stackSp.toNat ≤ STACK_MEM_HI.toNat

variable (h : Bank s p len xs rt b.list) (sel : selected (message s p xs len))
include h sel

theorem test (diff : distinct b = true) :
    GovernCheck.Spec s (init (slots p len xs) s) (ReceiptMaterialPrepare.total b)
      (setup rt b) := by
  have im := images h.wire diff
  obtain ⟨lo,ix,_⟩ := BankLayout.instruction h.wire.bank.wire h.wire.bank.low
  exact prepared im (inputs im lo ix) (ReceiptMaterialView.views h.wire diff) (h.address b rfl sel diff)
    (Nat.le_trans (by decide : 1016 ≤ 1448) h.depth)

theorem checked (entry : init (slots p len xs) s = .ok () t) :
    Prepared s t (slots p len xs) rt (message s p xs len) b := by
  have receipt := entry
  rw [ReceiptMaterialPrepare.parts,bind_ok_iff,OwnerContext.one] at receipt
  obtain ⟨u,read,_⟩ := receipt
  rw [ReceiptMaterialHeader.read,bind_ok_iff,OwnerContext.one] at read
  obtain ⟨_,op,_⟩ := read
  have diff := initial h.wire op
  have prep := test h sel diff
  have fr := prep.frame _ entry
  have level := fr.level
  have depth := h.depth
  have := ReceiptMaterialPrepare.bound b
  have im := images h.wire diff
  obtain ⟨lo,ix,_⟩ := BankLayout.instruction h.wire.bank.wire h.wire.bank.low
  exact ⟨⟨diff,prep.iff.mp ⟨_,entry⟩⟩,fr,ReceiptMaterialSpace.checked h.wire diff,
    (inputs im lo ix).later fr,by omega,Nat.le_trans (by omega) h.high⟩

theorem start (ok : Setup rt b) :
    ∃ t, init (slots p len xs) s = .ok () t ∧
      Prepared s t (slots p len xs) rt (message s p xs len) b := by
  obtain ⟨t,entry⟩ := (test h sel ok.1).iff.mpr ok.2
  exact ⟨t,entry,checked h sel entry⟩

end Program.ReceiptMaterialBank
