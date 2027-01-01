import CancelDispatchResult
import CancelWitnessGate

namespace Program.CancelEntryDispatch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows headers)
open BankReleaseTail (Fresh flag)
open CancelWitnessTail (Clean)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height tail code : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed corrected : Bool}

def markers (p height : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  CancelWitness.access height (UInt64.ofNat xs.length) (dataPtr (accPtr p xs 4))
    (accPtr p xs 6) packed

def start (p len height : Ptr) (xs : List SerializedAccSpec) : SolanaM Bool := do
  let packed ← CancelShape.decode (OwnerPair.message p xs) len
  headers p len xs
  let _ ← markers p height xs packed
  return packed

variable (h : CancelGateRaw.Runtime s p xs len e) (many : 7 ≤ xs.length)
include h many

theorem accept :
    start p len height xs s = .ok packed t ↔
      CancelDispatch.run p height s = .ok packed t ∧ Clean xs ∧ Fresh xs := by
  rw [start,bind_ok_iff,CancelDispatchRoute.accepted h.bank.wire h.bank.low,
    CancelGateResult.enough h.bank.wire many,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨b,u,shape,rest⟩
    obtain ⟨fmt,rfl⟩ := (CancelShapeBank.complete h.bank.wire h.bank.low).mp shape
    rw [bind_ok_iff,OwnerContext.one] at rest
    obtain ⟨v,pre,rest⟩ := rest
    rw [bind_ok_iff] at rest
    obtain ⟨extra,w,step,out⟩ := rest
    obtain ⟨rfl,rfl⟩ := (pure_ok_iff ..).mp out
    have fr := (CancelGateRaw.fixed h many).frame v pre
    obtain ⟨pass,clean,fresh,_⟩ := (CancelWitnessGate.accepted h.bank fr many).mp step
    exact ⟨⟨many,fmt,v,pre,pass⟩,clean,fresh⟩
  · rintro ⟨⟨_,fmt,v,pre,pass⟩,clean,fresh⟩
    have fr := (CancelGateRaw.fixed h many).frame v pre
    have step : markers p height xs packed v = .ok (flag xs) t :=
      (CancelWitnessGate.accepted h.bank fr many).mpr ⟨pass,clean,fresh,rfl⟩
    exact ⟨packed,s,(CancelShapeBank.complete h.bank.wire h.bank.low).mpr ⟨fmt,rfl⟩,
      by rw [bind pre,bind step];rfl⟩

theorem ready :
    (∃ t, start p len height xs s = .ok packed t) ↔
      CancelDispatchResult.Ready s p xs len height e packed ∧ Clean xs ∧ Fresh xs := by
  simp only [accept h many,← (CancelDispatchResult.checked h height packed).iff,exists_and_right]

end Program.CancelEntryDispatch
