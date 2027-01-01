import CancelLookupLoaded

namespace Program.CancelLookupResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec row : Raw} {k : Key} {bump : UInt8}

open CancelGateInput (slots rows)
open PlacementOrderAccount (Valid)
open PlacementBranchStart (buffer prepared)
open CancelLookupLink (Identity Linked)
variable {used : Nat}

open CancelLookupInput (first Prepared tail)

open CancelLookupDecision (Ready)
open CancelLookupFind (answer)
variable {rt : StartRule.Runtime}

open CancelLookupLoaded (Agrees Accepted Loaded)
variable (h : CancelGateRaw.Runtime s p xs len e)
    (gate : CancelDispatch.run p height s = .ok false t)
    (room : 560 ≤ s.stackSp.toNat)
include h gate room

theorem inputs :
    CancelGateInput.Input s p xs len e ∧ Frame s t 464 ∧
      CancelShape.Format (BankWire.message s p xs len) false ∧ 96 ≤ t.stackSp.toNat := by
  have spec := CancelDispatchResult.checked h height false
  have ready := spec.iff.mp ⟨t,gate⟩
  have fr := spec.frame t gate
  exact ⟨CancelGateRaw.input h ready.2.1,fr,ready.1,by have := fr.level;omega⟩

/-- Exact order admission for the observed legacy lookup. No initial
order status, current generation or expected revision is assumed. -/
theorem checked :
    (∃ u, CancelLookupInput.run p len xs t = .ok out u) ↔
      Ready s t p xs len e ∧ out = tail s p xs := by
  obtain ⟨fixed,fr,_,space⟩ := inputs h gate room
  exact CancelLookupDecision.complete fixed fr space

theorem policy (agreement : Agrees s t p xs len e rt) :
    (∃ u, CancelLookupInput.run p len xs t = .ok out u) ↔
      Accepted e rt (rows s p xs) ∧ out = tail s p xs := by
  rw [checked h gate room,CancelLookupLoaded.policy agreement]

theorem read (op : CancelLookupInput.run p len xs t = .ok out u) :
    Ready s t p xs len e ∧ out = tail s p xs ∧ Loaded s u p len xs := by
  obtain ⟨fixed,fr,fmt,space⟩ := inputs h gate room
  obtain ⟨ready,whereAt,later⟩ := CancelLookupDecision.accepted fixed fr space op
  exact ⟨ready,whereAt,CancelLookupLoaded.loaded fixed fmt ready (compose fr later)⟩

theorem rejected (bad : ¬ Ready s t p xs len e) :
    ∃ code v, CancelLookupInput.run p len xs t = .err code v ∧ traceOf v = traceOf s := by
  obtain ⟨fixed,fr,_,space⟩ := inputs h gate room
  exact CancelLookupQuiet.rejected fixed fr space bad

end Program.CancelLookupResult
