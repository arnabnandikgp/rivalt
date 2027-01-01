import CancelPackedLookupHeader
import CancelLookupInput
import CancelShape

namespace Program.CancelPackedLookupInput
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

def run (p len : Ptr) (xs : List SerializedAccSpec) :=
  let x := slots p xs len
  CancelPackedLookup.read x.order x.market x.ma x.exec x.pid (OwnerPair.message p xs)

def destination (p len : Ptr) (xs : List SerializedAccSpec) :=
  PlacementAddresses.destination (accPtr p xs 6) (OwnerPair.program p xs len) true

def first (p len : Ptr) (xs : List SerializedAccSpec) (id : Ptr) : SolanaM Unit := do
  CancelPackedLookup.locate id
  destination p len xs
  CancelPackedLookup.tag (dataPtr (accPtr p xs 6))

def Prepared (e : Governance.Env) (y : CancelGateBank.Rows) (id : Ptr) :=
  Location id ∧ Valid y.order e.runtime.clearing true ∧ Tagged y.order

def signed (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  CancelShape.id (BankWire.message s p xs len)

def address (p : Ptr) (xs : List SerializedAccSpec) (id : Ptr) :=
  CancelPick.row (dataPtr (accPtr p xs 6)) id

def record (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (id : Ptr) :=
  CancelPickRow.record (rows s p xs).order id

def tail (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (id : Ptr) :=
  atOffset (address p xs id) (terms (record s p xs id))

variable (h : CancelGateInput.Input s p xs len e) (fr : Frame s t used)
include h fr

theorem header :
    destination p len xs t = .ok () u ↔
      Valid (rows s p xs).order e.runtime.clearing true ∧ u = t := by
  have program := (CancelGateInput.images h).program
  have wire : BankObserved.Input s p xs len := ⟨h.wire,h.low,by have := h.room;omega⟩
  have view := LaneEndWitnessHeader.account wire fr (i:=6) (by have := h.many;omega)
    (h.original 6 (by decide))
  exact PlacementOrderAccount.checked view (keyAfter program fr)

theorem image (ok : Valid (rows s p xs).order e.runtime.clearing true) :
    Image t (accPtr p xs 6) (rows s p xs).order :=
  after ((CancelGateInput.slot h (i:=6) (by decide)).image h.low ok.2.2.1) fr

theorem checked :
    first p len xs id t = .ok () u ↔ Prepared e (rows s p xs) id ∧ u = t := by
  rw [first,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨v,locate,rest⟩
    obtain ⟨loc,same⟩ := CancelPackedLookupHeader.locate.mp locate
    subst v
    rw [bind_ok_iff,OwnerContext.one] at rest
    obtain ⟨v,head,last⟩ := rest
    obtain ⟨valid,eq⟩ := (header h fr).mp head
    subst v
    obtain ⟨tag,eq⟩ :=
      (CancelPackedLookupHeader.tag (image h fr valid).bytes valid.2.2.2).mp last
    exact ⟨⟨loc,valid,tag⟩,eq⟩
  · rintro ⟨⟨loc,valid,tag⟩,eq⟩
    refine ⟨t,CancelPackedLookupHeader.locate.mpr ⟨loc,rfl⟩,?_⟩
    rw [bind_ok_iff,OwnerContext.one]
    exact ⟨t,(header h fr).mpr ⟨valid,rfl⟩,
      (CancelPackedLookupHeader.tag (image h fr valid).bytes valid.2.2.2).mpr ⟨tag,eq⟩⟩

theorem load (fmt : CancelShape.Format (BankWire.message s p xs len) true) :
    loadU64 (OwnerPair.message p xs) 16 t = .ok (signed s p len xs) t := by
  obtain ⟨high,msg,_⟩ := BankLayout.instruction h.wire h.low
  exact CancelShape.readId (OwnerScratch.keepInput msg high (below fr)) fmt

end Program.CancelPackedLookupInput
