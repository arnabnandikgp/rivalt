import PlacementPackedEntry

namespace Program.PlacementPackedPass
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlacementBankOrder (branch)
open PlacementPackedEntry (next)
open PlacementPackedCheck (step Allowed)
open PlacementPackedDecision (scratch)
open PlacementPackedTrailer (Service)
open PlacementBankTail (Tail)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (fr : Frame s t 792)
    (room : 888 ≤ s.stackSp.toNat) (tail : Tail xs keys)
    (service : Service s t p xs len e)
include h ready fr room tail service

theorem accepted (clock : Ptr) : branch p len xs true clock t = .ok () u ↔
    ∃ mask, Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask ∧
      ∀ v, step s t p xs len = .ok mask v →
        Frame s v (scratch (BankWire.message s p xs len)) ∧ next s t p len clock xs mask v = .ok () u := by
  rw [PlacementPackedEntry.split h ready fr]
  constructor
  · rintro ⟨bits,v,op,run⟩
    have gate := PlacementPackedDecision.decision (mask:=bits) h ready fr room tail service
    refine ⟨bits,gate.1.mp ⟨v,op⟩,?_⟩
    intro w ok
    rw [op] at ok
    cases ok
    exact ⟨gate.2 _ op,run⟩
  · rintro ⟨bits,valid,rest⟩
    have gate := PlacementPackedDecision.decision (mask:=bits) h ready fr room tail service
    obtain ⟨v,op⟩ := gate.1.mpr valid
    exact ⟨bits,v,op,(rest v op).2⟩

end Program.PlacementPackedPass
