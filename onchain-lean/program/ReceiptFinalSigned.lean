import ReceiptFinalBank
import ReceiptFinalEffect
import ReceiptFinalRights
import ReceiptFinalDecision

namespace Program.ReceiptFinalSigned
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
open ReceiptFinalInput (Images identify)
open ReceiptFinalData (Data Width)
open ReceiptFinalSpace (Space)
open ReceiptFinalWire (init run enter)
open AdlPermitLive (Clock stamp)
open GovernProof (Success)
variable {slot : Ptr} {ev : List Bytes}

open ReceiptFinalDecision (rowsOf projected)
open ReceiptFinalBank (Bank Prepared checked start)
open ReceiptFinalRun (receipt)
open ReceiptFinalEffect (Written)
open ReceiptFinalRights (Conserved)
open ReceiptFinalData (width)

variable (h : Bank s p len xs rt rows)
include h

/-- The signed instruction checks the historical immutable commitment and all
mutable progress. Only a positive, source-specific refund calls Token. -/
theorem applied (op : ReceiptFinal.entry p s = .ok () t) :
    ∃ b : Bundle, rows = b.list ∧ admit rt (message s p xs len) b ∧
      Written s t (slots p len xs) b ∧ Conserved b (result b) := by
  obtain ⟨sel,sz,u,initial,run⟩ := (enter h.wire.bank).mp op
  obtain ⟨b,rfl⟩ := rowsOf (h.wire.count.trans sz)
  have ready := checked h sel initial
  obtain ⟨d,hd,linked⟩ := ready.accepted
  obtain ⟨a,paid⟩ := (ReceiptFinalOffer.checked ready.data (width hd)).mp run
  obtain ⟨⟨acc,yes,room⟩,effect⟩ := (receipt ready.data (width hd) ready.space
    ready.depth ready.high a (ready.token a)).committed paid
  exact ⟨b,rfl,⟨⟨sel,d,hd,linked,a,acc⟩,yes,room⟩,
    ReceiptFinalEffect.observed ready.frame ready.data effect,
    ReceiptFinalRights.conserved (width hd) a acc yes room⟩

theorem complete : Success (ReceiptFinal.entry p s) ↔
    ∃ out ev, attempt rt (message s p xs len) rows = some (out,ev) := by
  constructor
  · rintro ⟨_,op⟩
    obtain ⟨b,rfl,yes,_⟩ := applied h op
    exact ⟨_,_,ReceiptFinalDecision.attempted.mpr ⟨yes,rfl,rfl⟩⟩
  · rintro ⟨out,ev,op⟩
    obtain ⟨b,rfl,⟨⟨sel,d,hd,linked,a,acc⟩,yes⟩,_⟩ := projected op
    obtain ⟨u,init,ready⟩ := start h sel ⟨d,hd,linked⟩
    obtain ⟨t,run⟩ := (receipt ready.data (width hd) ready.space ready.depth ready.high
      a (ready.token a)).complete ⟨acc,yes⟩
    exact ⟨t,(enter h.wire.bank).mpr ⟨sel,ReceiptFinalInput.count h.wire,u,init,
      (ReceiptFinalOffer.checked ready.data (width hd)).mpr ⟨a,run⟩⟩⟩

/-- A declined model step means an error with the original visible
caller state, even if an event or transfer was provisionally attempted. -/
theorem refused : attempt rt (message s p xs len) rows = none ↔
    ∃ code st, ReceiptFinal.entry p s = .err code st ∧
      OwnerReceipt.visible s (ReceiptFinal.entry p s) = s := by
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


theorem accepted (op : ReceiptFinal.entry p s = .ok () t) :
    ∃ b : Bundle, rows = b.list ∧
      attempt rt (message s p xs len) rows = some ((result b).list,[event b]) ∧
      called rt (message s p xs len) rows = ReceiptFinalDecision.calls b ∧
      Written s t (slots p len xs) b ∧ Conserved b (result b) := by
  obtain ⟨b,rfl,yes,output,effect⟩ := applied h op
  exact ⟨b,rfl,ReceiptFinalDecision.attempted.mpr ⟨yes,rfl,rfl⟩,
    ReceiptFinalDecision.requested yes.1,output,effect⟩

end Program.ReceiptFinalSigned
