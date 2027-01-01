import ReceiptFinalPrepare
import ReceiptFinalToken
import ReceiptFinalOffer

namespace Program.ReceiptFinalBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame)
open StartInput (Input)
open BankWire (message)
open ReceiptFinalSpace (Space)
open ReceiptFinalWire (init run)
open ReceiptFinalData (Data Width inputs)
open ReceiptFinalInput (images initial)
open ReceiptFinalPrepare (prepared)

/-- Accept only the recorded address service and ordinary Token behavior
for requests actually reached. No clock or caller signer is needed. -/
structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) : Prop where
  wire : Input s p len xs rt rows
  depth : 1872 ≤ s.stackSp.toNat
  high : s.stackSp.toNat ≤ STACK_MEM_HI.toNat
  address : ∀ b : Bundle, rows = b.list → selected (message s p xs len) → distinct b = true →
    header rt b → ReceiptFinalPrepare.Service s (slots p len xs) rt b
  payments : ∀ (b : Bundle) t, rows = b.list → selected (message s p xs len) →
    distinct b = true → init (slots p len xs) s = .ok () t →
    eligible b → backing b → 0 < refund b → ReceiptFinalToken.Service t (slots p len xs) b

abbrev Setup (rt : Runtime) (b : Bundle) := distinct b = true ∧ header rt b ∧ linked rt b

structure Prepared (s t : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (b : Bundle) : Prop where
  accepted : Setup rt b
  frame : Frame s t 1176
  space : Space q b
  data : Data t q msg b
  depth : 696 ≤ t.stackSp.toNat
  high : t.stackSp.toNat ≤ STACK_MEM_HI.toNat
  token : eligible b → backing b → 0 < refund b → ReceiptFinalToken.Service t q b

variable (h : Bank s p len xs rt b.list) (sel : selected (message s p xs len))
include h sel

theorem test (diff : distinct b = true) :
    GovernCheck.Spec s (init (slots p len xs) s) 1176
      (header rt b ∧ linked rt b) := by
  have im := images h.wire diff
  obtain ⟨lo,ix,_⟩ := BankLayout.instruction h.wire.bank.wire h.wire.bank.low
  exact prepared im (inputs im lo ix) (h.address b rfl sel diff)
    (Nat.le_trans (by decide : 1176 ≤ 1872) h.depth)

theorem checked (entry : init (slots p len xs) s = .ok () t) :
    Prepared s t (slots p len xs) rt (message s p xs len) b := by
  have receipt := entry
  rw [ReceiptFinalPrepare.parts,bind_ok_iff,OwnerContext.one] at receipt
  obtain ⟨u,read,_⟩ := receipt
  rw [ReceiptFinalHeader.read,bind_ok_iff,OwnerContext.one] at read
  obtain ⟨_,op,_⟩ := read
  have diff := initial h.wire op
  have prep := test h sel diff
  have fr := prep.frame _ entry
  have level := fr.level
  have depth := h.depth
  have im := images h.wire diff
  obtain ⟨lo,ix,_⟩ := BankLayout.instruction h.wire.bank.wire h.wire.bank.low
  exact ⟨⟨diff,prep.iff.mp ⟨_,entry⟩⟩,fr,ReceiptFinalSpace.checked h.wire diff,
    (inputs im lo ix).later fr,by omega,Nat.le_trans (by omega) h.high,
    h.payments b t rfl sel diff entry⟩

theorem start (ok : Setup rt b) :
    ∃ t, init (slots p len xs) s = .ok () t ∧
      Prepared s t (slots p len xs) rt (message s p xs len) b := by
  obtain ⟨t,entry⟩ := (test h sel ok.1).iff.mpr ok.2
  exact ⟨t,entry,checked h sel entry⟩

end Program.ReceiptFinalBank
