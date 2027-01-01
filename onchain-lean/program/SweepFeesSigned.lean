import SweepFeesBank

namespace Program.SweepFeesSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame keyAfter)
open BankSlot (Slot)
open StartInput (Input)
open BankTable (descriptor member)
open SweepFeesInit (Images identify)
open SweepFeesWire (witnesses init)
variable {i j m : Nat} {r : Row}
open BankWire (message)
open SweepFeesWire (suffix route run)
open SweepFeesInput (Originals)
open SweepFeesEffect (Written)
open GovernProof (Success)
variable {ev : List Bytes}
open SweepFeesDecision (rowsOf attempted projected enter suffixOk)
open SweepFeesInput (images original initial)
open SweepFeesLayout (launch)
open SweepFeesPrepare (prepared)
open SweepFeesSettle (Launch)
open SweepFeesBank (Bank Prepared checked done start)
open SweepFeesEffect (observed)
open SweepFeesRun (receipt)
open SweepFeesFunds (Conserved conservation)

variable (h : Bank s p len xs rt rows)
include h

/-- Successful signed entry implies the full admission rule, exact fee,
custody and shard bytes, two ordered logs and one Token transfer. -/
theorem applied (op : SweepFees.entry p s = .ok () t) :
    ∃ b : Bundle, rows = b.list ∧ admit rt (message s p xs len) b ∧
      Written s t (slots p len xs) b ∧ Conserved b (result b) := by
  obtain ⟨sel,sz,u,initial,suffix⟩ := (enter h.wire.bank).mp op
  obtain ⟨b,rfl⟩ := rowsOf (h.wire.count.trans sz)
  obtain ⟨_,hd,linked,fr⟩ := checked h sel initial
  obtain ⟨v,check,run⟩ := (suffixOk h.wire fr).mp suffix
  have ready := done h sel initial check
  obtain ⟨d,_,_,keys⟩ := ready.accepted
  obtain ⟨⟨ok,tok,fit⟩,effect⟩ :=
    (receipt hd keys.1 ready.packet ready.token).committed run
  exact ⟨b,rfl,⟨⟨sel,d,hd,linked,keys,ok⟩,tok,fit⟩,
    observed hd ready.frame ready.packet effect,conservation hd keys.1 ok fit⟩

theorem complete : Success (SweepFees.entry p s) ↔
    ∃ out ev, attempt rt (message s p xs len) rows = some (out,ev) := by
  constructor
  · rintro ⟨_,op⟩
    obtain ⟨b,rfl,yes,_⟩ := applied h op
    exact ⟨_,_,attempted.mpr ⟨yes,rfl,rfl⟩⟩
  · rintro ⟨out,ev,op⟩
    obtain ⟨b,rfl,⟨⟨sel,d,hd,linked,keys,ok⟩,tok,fit⟩,_⟩ := projected op
    obtain ⟨u,v,init,wit,ready⟩ := start h sel ⟨d,hd,linked,keys⟩
    have fr := (checked h sel init).2.2.2
    obtain ⟨t,run⟩ := (receipt hd keys.1 ready.packet ready.token).complete ⟨ok,tok,fit⟩
    exact ⟨t,(enter h.wire.bank).mpr ⟨sel,SweepFeesInput.count h.wire,u,init,
      (suffixOk h.wire fr).mpr ⟨v,wit,run⟩⟩⟩

/-- A declined model step means an error with the original visible
caller state, even if an event or transfer was provisionally attempted. -/
theorem refused : attempt rt (message s p xs len) rows = none ↔
    ∃ code st, SweepFees.entry p s = .err code st ∧
      OwnerReceipt.visible s (SweepFees.entry p s) = s := by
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

theorem accepted (op : SweepFees.entry p s = .ok () t) :
    ∃ b : Bundle, rows = b.list ∧
      attempt rt (message s p xs len) rows = some ((result b).list,events b) ∧
      called rt (message s p xs len) rows = some (call b) ∧
      Written s t (slots p len xs) b ∧ Conserved b (result b) := by
  obtain ⟨b,rfl,yes,output,effect⟩ := applied h op
  exact ⟨b,rfl,attempted.mpr ⟨yes,rfl,rfl⟩,SweepFeesDecision.calls.mpr yes.1,output,effect⟩

end Program.SweepFeesSigned
