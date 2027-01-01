import CancelPackedLookupLoaded
import CancelPackedLookupQuiet
import CancelDispatchResult

namespace Program.CancelPackedLookupResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out id : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec page : Raw} {k : Key} {bump : UInt8}

open CancelLookupLink (Linked)
open CancelPickRule (Selected)

open CancelGateInput (slots rows)
open PlacementOrderAccount (Valid)
open PlacementBranchStart (buffer prepared)
open CancelPackedLookupHeader (Location Tagged Identity)
variable {used : Nat}

open CancelPackedLookupInput (first Prepared address tail record signed)

open CancelPackedLookupFind (answer derive finish call)

open CancelPackedLookupDecision (Ready)

open CancelPackedLookupPolicy (Agrees Accepted)
variable {rt : StartRule.Runtime}

open CancelPackedLookupLoaded (Loaded)
variable (h : CancelGateRaw.Runtime s p xs len e)
    (gate : CancelDispatch.run p height s = .ok true t)
    (room : 584 ≤ s.stackSp.toNat)
include h gate room

theorem inputs :
    CancelGateInput.Input s p xs len e ∧ Frame s t 464 ∧
      CancelShape.Format (BankWire.message s p xs len) true ∧ 120 ≤ t.stackSp.toNat := by
  have spec := CancelDispatchResult.checked h height true
  have ready := spec.iff.mp ⟨t,gate⟩
  have fr := spec.frame t gate
  exact ⟨CancelGateRaw.input h ready.2.1,fr,ready.1,by have := fr.level;omega⟩

/-- Exact order admission for the observed packed-page lookup. No initial
order status, current generation or expected revision is assumed. -/
theorem checked :
    (∃ u, CancelPackedLookupInput.run p len xs t = .ok out u) ↔
      Ready s t p xs len e ∧ out = tail s p xs (signed s p len xs) := by
  obtain ⟨fixed,fr,fmt,space⟩ := inputs h gate room
  exact CancelPackedLookupDecision.complete fixed fr fmt space

theorem policy (agreement : Agrees s t p xs len e rt) :
    (∃ u, CancelPackedLookupInput.run p len xs t = .ok out u) ↔
      Accepted e rt (rows s p xs) (signed s p len xs) ∧ out = tail s p xs (signed s p len xs) := by
  rw [checked h gate room,CancelPackedLookupPolicy.policy agreement]

theorem read (op : CancelPackedLookupInput.run p len xs t = .ok out u) :
    Ready s t p xs len e ∧ out = tail s p xs (signed s p len xs) ∧ Loaded s u p len xs (signed s p len xs) := by
  obtain ⟨fixed,fr,fmt,space⟩ := inputs h gate room
  obtain ⟨ready,whereAt,later⟩ := CancelPackedLookupDecision.accepted fixed fr fmt space op
  exact ⟨ready,whereAt,CancelPackedLookupLoaded.loaded fixed fmt ready (compose fr later)⟩

theorem rejected (bad : ¬ Ready s t p xs len e) :
    ∃ code v, CancelPackedLookupInput.run p len xs t = .err code v ∧ traceOf v = traceOf s := by
  obtain ⟨fixed,fr,fmt,space⟩ := inputs h gate room
  exact CancelPackedLookupQuiet.rejected fixed fr fmt space bad

end Program.CancelPackedLookupResult
