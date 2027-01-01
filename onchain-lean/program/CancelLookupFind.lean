import CancelLookupInput
import PlacementLegacyFind

namespace Program.CancelLookupFind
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

def legacy (p len : Ptr) (xs : List SerializedAccSpec) (target : Ptr) :=
  PlacementAddresses.legacy target (OwnerPair.program p xs len)
    (keyPtr (accPtr p xs 4)) (dataPtr (accPtr p xs 6)+42)

/-- The actual address response for the margin key and the eight stored
ID bytes. A failed lookup has no successful cancellation path. -/
def answer (t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  PlacementLegacyFind.answer (prepared t) (buffer t) (OwnerPair.program p xs len)
    (keyPtr (accPtr p xs 4)) (dataPtr (accPtr p xs 6)+42)

def finish (p : Ptr) (xs : List SerializedAccSpec) (target : Ptr) (bump : UInt8) (q : Ptr) :
    SolanaM Ptr := do
  let row := dataPtr (accPtr p xs 6)
  CancelLookup.identity row (keyPtr (accPtr p xs 4)) (keyPtr (accPtr p xs 6)) target bump
  CancelLookup.link row (dataPtr (accPtr p xs 5)) (dataPtr (accPtr p xs 2))
  return q

def call (p len : Ptr) (xs : List SerializedAccSpec) (q : Ptr) : SolanaM Ptr := do
  let target ← stackAlloc 40
  let bump ← legacy p len xs target
  finish p xs target bump q

theorem parts (p len : Ptr) (xs : List SerializedAccSpec) :
    CancelLookupInput.run p len xs = (first p len xs >>= call p len xs) := by
  simp only [first,GovernRole.assoc]
  rfl

theorem returned (room : 96 ≤ t.stackSp.toNat)
    (found : answer t p len xs = some (k,bump)) :
    ∃ v, legacy p len xs (buffer t) (prepared t) = .ok bump v ∧
      Frame t v 96 ∧ KeyAt v (buffer t) k := by
  have initial := PlacementBranchStart.frame (s:=t) (by omega)
  have level : (buffer t).toNat+40 = t.stackSp.toNat := initial.level
  obtain ⟨v,op,addr,_,fr⟩ := PlacementLegacyFind.returned initial
    (by change 56 ≤ (buffer t).toNat;omega) (by omega) found
  exact ⟨v,op,fr,addr⟩

theorem reached (room : 96 ≤ t.stackSp.toNat) (op : call p len xs q t = .ok out u) :
    ∃ k bump v, answer t p len xs = some (k,bump) ∧ Frame t v 96 ∧
      KeyAt v (buffer t) k ∧ finish p xs (buffer t) bump q v = .ok out u := by
  rw [call,bind (PlacementBranchStart.allocated t)] at op
  cases got : answer t p len xs with
  | none =>
    obtain ⟨code,v,no⟩ := PlacementLegacyFind.missing got
    unfold legacy at op
    rw [refused no] at op
    cases op
  | some pair =>
    obtain ⟨k,b⟩ := pair
    obtain ⟨v,hit,fr,addr⟩ := returned room got
    rw [bind hit] at op
    exact ⟨k,b,v,rfl,fr,addr,op⟩

end Program.CancelLookupFind
