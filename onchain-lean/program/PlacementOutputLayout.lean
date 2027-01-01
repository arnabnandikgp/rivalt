import PlacementDepartureResult
import PlacementPersisted
import PlacementOutputEq

namespace Program.PlacementOutputLayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankTail (Tail rest)
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open AccountView (dataPtr keyPtr)
open CollectSequence (bind refused)
open PlacementChosen (Chosen cursor)
open PlacementTickPass (position)
open PlacementDepartureSpan (span selected apart)
open PlacementSiteGate (Admissible Prepared)
open PlacementRequestTerms (Valid)
open PlacementPostingSlot (number)
open PlacementDepartureInput (record)
open PlacementDepartureStart (Start margin)
open PlacementDepartureSteps (depart movement afterCounters)
open PlacementDepartureGate (AllowedExit EventStep)
open PlacementDepartureClear (clear counters)
variable {s t u v w y z : SvmState} {p len ctx i height total cost retained : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip : Raw} {k : Key} {b : UInt8} {m n : Nat}

open PlacementDepartureResult (Result)
open PlacementDepartureSpan (table)
open Governance (asBytes)

def page (p len : Ptr) (xs : List SerializedAccSpec) := dataPtr (slots p xs len).order
def ownerKey (p len : Ptr) (xs : List SerializedAccSpec) := keyPtr (slots p xs len).ma
def actorKey (p len : Ptr) (xs : List SerializedAccSpec) := keyPtr (slots p xs len).actor

structure Layout (p len : Ptr) (xs : List SerializedAccSpec) : Prop where
  actor : 0x400000000 ≤ (actorKey p len xs).toNat
  owner : 0x400000000 ≤ (ownerKey p len xs).toNat
  actorEnd : (actorKey p len xs).toNat+32 ≤ (margin p len xs).toNat
  ownerEnd : (ownerKey p len xs).toNat+32 ≤ (margin p len xs).toNat
  beforeRecord : (margin p len xs).toNat+1698 ≤ (record p len xs).toNat
  beforePage : (record p len xs).toNat+124 ≤ (page p len xs).toNat
  msg : (page p len xs).toNat+6349 ≤ (OwnerPair.message p xs).toNat

theorem layout (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys) : Layout p len xs := by
  have fixed := PlacementRawEntry.input h ready.1
  have tab := table h ready tail
  have many := fixed.many
  have pageSize : (BankTable.descriptor xs 9).dataLen.toNat = 6349 := by
    rw [← BankTable.size (s:=s) (p:=p)]
    exact ready.2.2.2.2.2
  have item : BankTable.Data xs 9 6349 :=
    ⟨by omega,pageSize,(PlacementBankTail.witness ready tail).passive 9 (by decide) (by omega)⟩
  have actor := BankTable.bound tab (i:=0) (by omega)
  have owner := BankTable.bound tab fixed.ma.index
  have first : 0x400000000 ≤ (accPtr p xs 0).toNat := actor.base
  have second : 0x400000000 ≤ (accPtr p xs 7).toNat := owner.base
  have before := BankRegion.ends tab (i:=0) (j:=7) (by omega) (by decide) (by omega)
  have ak := actor.key
  have mk := owner.key
  have slot := owner.data
  have endAt : (keyPtr (accPtr p xs 0)).toNat+32 ≤ (dataPtr (accPtr p xs 7)).toNat := by
    have ge := (BankSpan.before actor).1
    exact Nat.le_trans ge (Nat.le_trans (Nat.le_add_right _ _) (Nat.le_trans before (by omega)))
  exact ⟨Nat.le_trans first (by rw [actorKey];change _ ≤ (keyPtr (accPtr p xs 0)).toNat;omega),
    Nat.le_trans second (by rw [ownerKey];change _ ≤ (keyPtr (accPtr p xs 7)).toNat;omega),
    endAt,(BankSpan.before owner).1,BankTable.next tab fixed.ma fixed.exec.index,
    BankTable.next tab fixed.exec item.index,BankTable.tail tab item⟩

theorem recordOffset (layout : Layout p len xs) :
    (record p len xs+10).toNat = (record p len xs).toNat+10 := by
  have bound := layout.beforePage
  have := (page p len xs).toNat_lt
  exact u64_add_ofNat_toNat_noWrap (k:=10) (by omega)

end Program.PlacementOutputLayout
