import CancelLookupLink
import CancelGateResult
import PlacementBranchStart

namespace Program.CancelLookupInput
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

def run (p len : Ptr) (xs : List SerializedAccSpec) :=
  let x := slots p xs len
  CancelLookup.read x.order x.market x.ma x.exec x.pid

def destination (p len : Ptr) (xs : List SerializedAccSpec) :=
  PlacementAddresses.destination (accPtr p xs 6) (OwnerPair.program p xs len) false

def first (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Ptr := do
  destination p len xs
  Individual.fields (dataPtr (accPtr p xs 6))

def Prepared (e : Governance.Env) (y : CancelGateBank.Rows) :=
  Valid y.order e.runtime.clearing false ∧ Codec y.order

def tail (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  atOffset (dataPtr (accPtr p xs 6)) (terms (rows s p xs).order)

variable (h : CancelGateInput.Input s p xs len e) (fr : Frame s t used)
include h fr

theorem header :
    destination p len xs t = .ok () u ↔
      Valid (rows s p xs).order e.runtime.clearing false ∧ u = t := by
  have program := (CancelGateInput.images h).program
  have wire : BankObserved.Input s p xs len := ⟨h.wire,h.low,by have := h.room;omega⟩
  have view := LaneEndWitnessHeader.account wire fr (i:=6) (by have := h.many;omega)
    (h.original 6 (by decide))
  exact PlacementOrderAccount.checked view (keyAfter program fr)

theorem image (ok : Valid (rows s p xs).order e.runtime.clearing false) :
    Image t (accPtr p xs 6) (rows s p xs).order :=
  after ((CancelGateInput.slot h (i:=6) (by decide)).image h.low ok.2.2.1) fr

theorem checked :
    first p len xs t = .ok out u ↔
      Prepared e (rows s p xs) ∧ out = tail s p xs ∧ u = t := by
  rw [first,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨v,head,fields⟩
    obtain ⟨valid,eq⟩ := (header h fr).mp head
    subst v
    obtain ⟨codec,eq,same⟩ :=
      (IndividualRead.fields (image h fr valid).bytes valid.2.2.2).mp fields
    exact ⟨⟨valid,codec⟩,eq,same⟩
  · rintro ⟨⟨valid,codec⟩,eq,same⟩
    exact ⟨t,(header h fr).mpr ⟨valid,rfl⟩,
      (IndividualRead.fields (image h fr valid).bytes valid.2.2.2).mpr ⟨codec,eq,same⟩⟩

end Program.CancelLookupInput
