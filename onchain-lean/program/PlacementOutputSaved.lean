import PlacementOutputBank

namespace Program.PlacementOutputSaved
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

open PlacementOutputLayout (page ownerKey actorKey Layout)
variable {j : Ptr} {data : Bytes}

open PlacementOutputWindow (Stable)
open PlacementOutputLayout (layout)
open PlacementPackedTrailer (rev ident)
open PlaceBinding (generation)
open PlaceWritten (Sources)
variable {msg : Bytes} {book : PlacementBank.Rows}

open PlacementOutputBank (Bank)
open PlacementPostingStore (finish)

def image (msg : Bytes) (book : PlacementBank.Rows) (cost : Ptr) :=
  PlaceSaved.stored true (PlacementDestination.old book.order.data (ident msg))
    (PlaceLayout.placed msg book.ma.account.key (key book.exec 10) book.actor.account.key
      (ident msg) (generation msg) (rev msg+1) cost (byte book.order 9))

def write (p len : Ptr) (xs : List SerializedAccSpec) (msg : Bytes)
    (book : PlacementBank.Rows) (cost total : Ptr) :=
  PlacementOutput.write (page p len xs) (OwnerPair.message p xs) (ownerKey p len xs)
    (record p len xs) (actorKey p len xs) (ident msg) (generation msg)
    (rev msg+1) cost total (byte book.order 9) true

def Saved (s t w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (cost total : Ptr) :=
  let msg := BankWire.message s p xs len
  let book := rows s p xs
  PlacementPersisted.Result t w (page p len xs) (ident msg) book.order.data
    (image msg book cost) (201+PlaceShape.rows msg*44) total

theorem persist (h : Bank t p len xs msg book) (ok : Valid e msg book ip retained)
    (room : 232 ≤ t.stackSp.toNat) (cost total : Ptr) :
    ∃ w, write p len xs msg book cost total t = .ok () w ∧
      PlacementPersisted.Result t w (page p len xs) (ident msg) book.order.data
        (image msg book cost) (201+PlaceShape.rows msg*44) total := by
  have policy : PlaceTerms.Policy msg := ok.2.2.2.2.2.2.1
  have after : (page p len xs).toNat+book.order.data.length ≤ (OwnerPair.message p xs).toNat :=
    by rw [h.size];exact h.afterPage
  rw [write,PlacementOutputEq.same (packed:=true) h.source h.original h.size after h.high ok.1 policy]
  exact PlacementPersisted.packed h.source h.original h.size h.afterPage ok.1 policy room _ _ _ _ _ _

theorem route (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (i ctx cost total : Ptr) :
    finish s p len xs i ctx cost total = (depart p len xs ctx i >>= fun _ =>
      write p len xs (BankWire.message s p xs len) (rows s p xs) cost total) := rfl

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (first : Frame s v m)
    (start : Start s v z p len xs ctx i total e ip)
    (ok : Valid e (BankWire.message s p xs len) (rows s p xs) ip retained)
    (space : 640 ≤ z.stackSp.toNat)
include h ready tail chosen first start ok space

theorem receipt (run : finish s p len xs i ctx cost total z = .ok () w) :
    ∃ u t, Result s z u t p len xs e ip ∧ Saved s t w p len xs cost total := by
  rw [route,bind_ok_iff,OwnerContext.one] at run
  obtain ⟨t,step,store⟩ := run
  obtain ⟨u,result⟩ := PlacementDepartureResult.receipt h ready tail chosen start step
  obtain ⟨bank,room⟩ := PlacementOutputBank.reached h ready tail chosen first start result space
  obtain ⟨y,op,bytes⟩ := persist bank ok room cost total
  rw [op] at store
  cases store
  exact ⟨u,t,result,bytes⟩

theorem decision (cost : Ptr) :
    (∃ w, finish s p len xs i ctx cost total z = .ok () w) ↔
      AllowedExit s p len xs e ip := by
  constructor
  · rintro ⟨w,run⟩
    obtain ⟨_,_,result,_⟩ := receipt h ready tail chosen first start ok space run
    exact result.allowed
  · intro yes
    obtain ⟨t,step⟩ := (PlacementDepartureGate.guard h ready tail start).mpr yes
    obtain ⟨_,out⟩ := PlacementDepartureResult.receipt h ready tail chosen start step
    obtain ⟨bank,room⟩ := PlacementOutputBank.reached h ready tail chosen first start out space
    obtain ⟨w,op,_⟩ := persist bank ok room cost total
    exact ⟨w,by rw [route,bind step,op]⟩

end Program.PlacementOutputSaved
