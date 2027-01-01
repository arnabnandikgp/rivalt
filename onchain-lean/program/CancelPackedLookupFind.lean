import CancelPackedLookupInput
import PlacementPageFind

namespace Program.CancelPackedLookupFind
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

def derive (p len : Ptr) (xs : List SerializedAccSpec) (target : Ptr) :=
  let page := dataPtr (accPtr p xs 6)
  PlacementAddresses.page target (OwnerPair.program p xs len) (page+10) (page+42) (page+106)

/-- Use the header's own margin, financial key and page number. The
fixed margin and record have not yet been matched to these bytes. -/
def answer (t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  let page := dataPtr (accPtr p xs 6)
  PlacementPageFind.answer (prepared t) (buffer t) (OwnerPair.program p xs len)
    (page+10) (page+42) (page+106)

def finish (p : Ptr) (xs : List SerializedAccSpec) (target : Ptr) (bump : UInt8) (id : Ptr) :
    SolanaM Ptr := do
  let page := dataPtr (accPtr p xs 6)
  CancelPackedLookup.identity page (keyPtr (accPtr p xs 4)) (dataPtr (accPtr p xs 5)+10)
    (keyPtr (accPtr p xs 6)) target bump
  let q ← CancelPick.select page id
  CancelLookup.link (address p xs id) (dataPtr (accPtr p xs 5)) (dataPtr (accPtr p xs 2))
  return q

def call (p len : Ptr) (xs : List SerializedAccSpec) (id : Ptr) : SolanaM Ptr := do
  let target ← stackAlloc 40
  let bump ← derive p len xs target
  finish p xs target bump id

theorem parts (p len : Ptr) (xs : List SerializedAccSpec) :
    CancelPackedLookupInput.run p len xs = (do
      let id ← loadU64 (OwnerPair.message p xs) 16
      first p len xs id
      call p len xs id : SolanaM Ptr) := by
  simp only [first,GovernRole.assoc]
  rfl

theorem returned (room : 120 ≤ t.stackSp.toNat)
    (found : answer t p len xs = some (k,bump)) :
    ∃ v, derive p len xs (buffer t) (prepared t) = .ok bump v ∧
      Frame t v 120 ∧ KeyAt v (buffer t) k := by
  have initial := PlacementBranchStart.frame (s:=t) (by omega)
  have level : (buffer t).toNat+40 = t.stackSp.toNat := initial.level
  obtain ⟨v,op,addr,_,fr⟩ := PlacementPageFind.returned initial
    (by change 80 ≤ (buffer t).toNat;omega) (by omega) found
  exact ⟨v,op,fr,addr⟩

theorem reached (room : 120 ≤ t.stackSp.toNat) (op : call p len xs q t = .ok out u) :
    ∃ k bump v, answer t p len xs = some (k,bump) ∧ Frame t v 120 ∧
      KeyAt v (buffer t) k ∧ finish p xs (buffer t) bump q v = .ok out u := by
  rw [call,bind (PlacementBranchStart.allocated t)] at op
  cases got : answer t p len xs with
  | none =>
    obtain ⟨code,v,no⟩ := PlacementPageFind.missing got
    unfold derive at op
    rw [refused no] at op
    cases op
  | some pair =>
    obtain ⟨k,b⟩ := pair
    obtain ⟨v,hit,fr,addr⟩ := returned room got
    rw [bind hit] at op
    exact ⟨k,b,v,rfl,fr,addr,op⟩

end Program.CancelPackedLookupFind
