import PlacementOutputWindow

namespace Program.PlacementOutputBank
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

structure Bank (t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (msg : Bytes) (book : PlacementBank.Rows) : Prop where
  source : Sources t (page p len xs) (ownerKey p len xs) (record p len xs+10)
    (actorKey p len xs) (OwnerPair.message p xs) book.ma.account.key (key book.exec 10)
    book.actor.account.key msg
  original : FundBuffer.Source t (page p len xs) book.order.data
  size : book.order.data.length = 6349
  afterPage : (page p len xs).toNat+6349 ≤ (OwnerPair.message p xs).toNat
  high : 0x400000000 ≤ (page p len xs).toNat

theorem bank (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (same : Stable s t p len xs) (low : t.stackSp.toNat ≤ 0x400000000) :
    Bank t p len xs (BankWire.message s p xs len) (rows s p xs) := by
  have lay := layout h ready tail
  have first := lay.actorEnd
  have second := lay.ownerEnd
  have sep := lay.beforeRecord
  have order := lay.beforePage
  have high := lay.actor
  have post := lay.msg
  have size : (rows s p xs).order.data.length = 6349 := ready.2.2.2.2.2
  have fixed := PlacementRawEntry.input h ready.1
  have images := PlacementBankInput.images fixed
  have actor := PlacementBankInput.slot fixed (i:=0) (by decide)
  have dst := PlacementBankInput.slot fixed (i:=9) (by decide)
  have address : BytesAt s (ownerKey p len xs) (asBytes (rows s p xs).ma.account.key) :=
    images.ma.info.address.bytes
  have actorBytes : BytesAt s (actorKey p len xs) (asBytes (rows s p xs).actor.account.key) :=
    actor.info.address.bytes
  have off := PlacementOutputLayout.recordOffset lay
  have financial : BytesAt s (record p len xs+10) (asBytes (key (rows s p xs).exec 10)) := by
    have rl := images.execSize
    have := (page p len xs).toNat_lt
    exact ⟨by rw [asBytes,width];omega,AccountImage.asKey images.exec.bytes 10 (by omega)⟩
  have parsed := (BankLayout.instruction h.bank.wire h.bank.low).2.1
  have pageData : BytesAt s (page p len xs) (rows s p xs).order.data := dst.data
  exact ⟨⟨PlacementOutputWindow.early lay same address lay.owner (by rw [asBytes,width];exact second),
    PlacementOutputWindow.financial lay same financial (by rw [asBytes,width]),
    PlacementOutputWindow.early lay same actorBytes lay.actor (by rw [asBytes,width];exact first),
    PlacementOutputWindow.message lay same parsed,by omega,by omega,by omega,by omega⟩,
    ⟨PlacementOutputWindow.destination lay same pageData size,by omega⟩,size,post,by omega⟩

theorem reached (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (chosen : Chosen s p xs e i ip) (first : Frame s v m)
    (start : Start s v z p len xs ctx i total e ip)
    (out : Result s z u t p len xs e ip) (space : 640 ≤ z.stackSp.toNat) :
    Bank t p len xs (BankWire.message s p xs len) (rows s p xs) ∧ 232 ≤ t.stackSp.toNat := by
  have level := PlacementDepartureResult.level out
  have small : PlacementDepartureMovement.depth ip ≤ 408 := by
    unfold PlacementDepartureMovement.depth
    split <;> decide
  have hi := start.data.limit
  have lo := start.data.low
  exact ⟨bank h ready tail (PlacementOutputWindow.stable h ready tail chosen first start out)
    (by omega),by omega⟩

end Program.PlacementOutputBank
