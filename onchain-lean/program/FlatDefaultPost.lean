import FlatDefaultAdjust
import FlatDefaultRows

namespace Program.FlatDefaultPost
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultSpace (Space)
open FlatDefaultData (Data Width)
open FlatDefaultBudget (charges residues nfit rfit)
open FlatDefaultReserve (atom returned)
open FlatDefaultToken (Transfer Called Drawn Returned Service)
open FlatDefaultFrame (Stable stable refundInput)
open FlatDefaultPackets (returnPayment)
open FlatDefaultSeedsTable (payout)
open SweepFeesMath (plus minus)
open LaneEndSigns (wordNat)
open SweepFeesEligible (load)
open FundSpec (Spec)

open FlatDefaultMove (Paid)
open FlatDefaultDebt (low high)
open FlatDefaultReserve (difference)
open WideValue (join)
open WideMemory (value)
open SweepFeesEligible (requireStep)
open FlatDefaultLimits (sequence)

open FlatDefaultChain (Chain)
open FlatDefaultWriteWords (doubleAt)
open CollectSequence (bind)
variable {p0 p1 p2 p3 : Ptr}

open FlatDefaultRows (Rows changed)
open FlatDefaultAdjust (debit credit)
open FlatDefaultFrame (Stable)
open FlatDefaultSpace (ptr row)
open FlatDefaultOffer (write)

abbrev post (q : Slots) (b : Bundle) :=
  write q (atom b) (returned b) (low b) (high b) (UInt64.ofNat (gross b)) (UInt64.ofNat (pending b))

theorem sequence (q : Slots) (b : Bundle) :
    post q b = (do
      FlatDefault.charge (dataPtr q.j) (← loadU64 (dataPtr q.risk) 197)
        (UInt64.ofNat (gross b)) (UInt64.ofNat (pending b))
      FlatDefault.totals (dataPtr q.j) (atom b) (returned b) (low b) (high b)
      debit (dataPtr q.i) (difference b)
      credit (dataPtr q.l) (difference b)
      FlatDefaultWriteWords.clear (dataPtr q.ip)
      FlatDefault.step (dataPtr q.r) 108
      FlatDefault.step (dataPtr q.ma) 101
      FlatDefault.available (dataPtr q.pool) (low b) (high b) : SolanaM Unit) := by
  simp only [post,write,FlatDefaultAdjust.adjust,FlatDefaultAdjust.clear,GovernRole.assoc]

theorem updated (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (h : Paid s t q b) (acc : accounting b) (valid : valid b) (room : room b) (ok : counters b) :
    ∃ u, post q b t = .ok () u ∧ Rows s t u q b changed := by
  have enc := FlatDefaultDebt.exactDebt (FlatDefaultDebt.encodedDebt im.ip.bytes w.ip) valid acc.1
  have risk : BytesAt t (dataPtr q.risk) b.risk.raw.data := (h.frame.original sp 3 im.risk).image
  have read : t.readU64 (dataPtr q.risk+197) = word b.risk.raw 197 :=
    OwnerRead.wordAt risk 197 (by have := w.risk;omega)
  have j : BytesAt t (dataPtr q.j) b.j.raw.data := (h.frame.original sp 16 im.j).image
  obtain ⟨t1,a1,x1⟩ := FlatDefaultJournal.charge j w.j acc
  obtain ⟨t2,a2,x2⟩ := FlatDefaultJournal.total x1 w acc room enc
  have y2 := (FlatDefaultRows.init h w).add sp 16 x2
  have i : BytesAt t2 (dataPtr q.i) b.i.raw.data := (y2.frame.original sp 8 im.i).image
  obtain ⟨t3,a3,x3⟩ := FlatDefaultAdjust.debited i w acc room
  have y3 := y2.add sp 8 x3
  have l : BytesAt t3 (dataPtr q.l) b.l.raw.data := (y3.frame.original sp 12 im.l).image
  obtain ⟨t4,a4,x4⟩ := FlatDefaultAdjust.credited l w acc ok
  have y4 := y3.add sp 12 x4
  have ip : BytesAt t4 (dataPtr q.ip) b.ip.raw.data := (y4.frame.original sp 5 im.ip).image
  obtain ⟨t5,a5,x5⟩ := FlatDefaultWriteWords.cleared ip w.ip
  have y5 := y4.add sp 5 x5
  have r : BytesAt t5 (dataPtr q.r) b.r.raw.data := (y5.frame.original sp 7 im.r).image
  obtain ⟨t6,a6,x6⟩ := (FlatDefaultChain.init r).bump 108 (by have := w.r;omega) ok.2.1
  have y6 := y5.add sp 7 x6
  have ma : BytesAt t6 (dataPtr q.ma) b.ma.raw.data := (y6.frame.original sp 4 im.ma).image
  obtain ⟨t7,a7,x7⟩ := (FlatDefaultChain.init ma).bump 101 (by have := w.ma;omega) ok.2.2.1
  have y7 := y6.add sp 4 x7
  have pool : BytesAt t7 (dataPtr q.pool) b.pool.raw.data := (y7.frame.original sp 15 im.pool).image
  obtain ⟨t8,a8,x8⟩ := FlatDefaultAdjust.increased pool w acc ok enc
  refine ⟨t8,?_,y7.add sp 15 x8⟩
  rw [sequence,load,read,bind a1,bind a2,bind a3,bind a4,bind a5,
    show (108:Ptr) = UInt64.ofNat 108 by rfl,bind a6,
    show (101:Ptr) = UInt64.ofNat 101 by rfl,bind a7]
  exact a8

end Program.FlatDefaultPost
