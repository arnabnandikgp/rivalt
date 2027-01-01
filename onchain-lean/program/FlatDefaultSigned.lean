import FlatDefaultBank
import FlatDefaultEffect

namespace Program.FlatDefaultSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame)
open StartInput (Input)
open BankWire (message)
open FlatDefaultInput (Images identify)
open FlatDefaultData (Data Width)
open FlatDefaultSpace (Space)
open FlatDefaultWire (init run enter)
open AdlPermitLive (Clock stamp)
open GovernProof (Success)
variable {slot : Ptr} {ev : List Bytes}

open FlatDefaultDecision (rowsOf projected)
open FlatDefaultBank (Bank Prepared checked start planned)
open FlatDefaultRun (receipt)
open FlatDefaultEffect (Written)
open FlatDefaultRights (Conserved)
open FlatDefaultData (width)

variable (h : Bank s p len xs rt rows)
include h

/-- The signed local-unified instruction. On commitment the debt is
removed, the same insurance vault bears the net cost, and the journal
tracks gross draw, refund and face separately. -/
theorem applied (op : FlatDefault.entry p s = .ok () t) :
    ∃ b : Bundle, rows = b.list ∧ admit rt s.slot (message s p xs len) b ∧
      Written s t (slots p len xs) b ∧ Conserved b (result b) := by
  obtain ⟨sel,sz,u,initial,run⟩ := (enter h.wire.bank).mp op
  obtain ⟨b,rfl⟩ := rowsOf (h.wire.count.trans sz)
  have ready := checked h sel initial
  obtain ⟨d,hd,linked⟩ := ready.accepted
  obtain ⟨eligible,acc,paid⟩ := (planned ready sel).mp run
  obtain ⟨accepted,effect⟩ := (receipt ready.data (width hd) ready.space ready.depth ready.high
    acc eligible.2.2.1 (ready.token eligible acc)).committed paid
  exact ⟨b,rfl,⟨⟨sel,d,hd,linked,eligible,acc⟩,accepted⟩,
    FlatDefaultEffect.observed ready.frame ready.data effect,effect.conserved⟩

theorem complete : Success (FlatDefault.entry p s) ↔
    ∃ out ev, attempt rt s.slot (message s p xs len) rows = some (out,ev) := by
  constructor
  · rintro ⟨_,op⟩
    obtain ⟨b,rfl,yes,_⟩ := applied h op
    exact ⟨_,_,FlatDefaultDecision.attempted.mpr ⟨yes,rfl,rfl⟩⟩
  · rintro ⟨out,ev,op⟩
    obtain ⟨b,rfl,⟨⟨sel,d,hd,linked,eligible,acc⟩,yes⟩,_⟩ := projected op
    obtain ⟨u,init,ready⟩ := start h sel ⟨d,hd,linked⟩
    obtain ⟨t,run⟩ := (receipt ready.data (width hd) ready.space ready.depth ready.high
      acc eligible.2.2.1 (ready.token eligible acc)).complete yes
    exact ⟨t,(enter h.wire.bank).mpr ⟨sel,FlatDefaultInput.count h.wire,u,init,
      (planned ready sel).mpr ⟨eligible,acc,run⟩⟩⟩

/-- A declined model step means an error with the original visible
caller state, even if an event or transfer was provisionally attempted. -/
theorem refused : attempt rt s.slot (message s p xs len) rows = none ↔
    ∃ code st, FlatDefault.entry p s = .err code st ∧
      OwnerReceipt.visible s (FlatDefault.entry p s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,_,hit⟩ := (complete h).mp ok
    rw [no] at hit;contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : attempt rt s.slot (message s p xs len) rows with
    | none => rfl
    | some pair =>
      obtain ⟨out,ev⟩ := pair
      obtain ⟨_,hit⟩ := (complete h).mpr ⟨out,ev,step⟩
      rw [err] at hit;contradiction


theorem accepted (op : FlatDefault.entry p s = .ok () t) :
    ∃ b : Bundle, rows = b.list ∧
      attempt rt s.slot (message s p xs len) rows = some ((result b).list,[event b]) ∧
      called rt s.slot (message s p xs len) rows = FlatDefaultRule.attempted b ∧
      Written s t (slots p len xs) b ∧ Conserved b (result b) := by
  obtain ⟨b,rfl,yes,output,effect⟩ := applied h op
  exact ⟨b,rfl,FlatDefaultDecision.attempted.mpr ⟨yes,rfl,rfl⟩,
    FlatDefaultDecision.calls yes.1,output,effect⟩

end Program.FlatDefaultSigned
