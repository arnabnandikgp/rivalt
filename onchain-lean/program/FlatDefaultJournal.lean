import FlatDefaultTests
import FlatDefaultWriteWords

namespace Program.FlatDefaultJournal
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

theorem highWord (a : Ptr) (n : Nat) (eq : a.toNat = n) : join a 0 = n :=
  (FlatDefaultTests.zeroHigh a).trans eq

theorem charge (im : BytesAt s p b.j.raw.data) (sz : 204 ≤ b.j.raw.data.length)
    (acc : accounting b) :
    ∃ t, FlatDefault.charge p (word b.risk.raw 197) (UInt64.ofNat (gross b))
      (UInt64.ofNat (pending b)) s = .ok () t ∧ Chain s t p b.j.raw.data (charged b) 148 := by
  have grossFit : (UInt64.ofNat (gross b)).toNat = gross b := by
    have := (charges acc.2.2.2.1).2.1
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt this (by decide : cap < 2^64))]
  have pendingFit : (UInt64.ofNat (pending b)).toNat = pending b := by
    have := (residues acc).2.2.1
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_trans this (by decide : scale < 2^64))]
  obtain ⟨t,a,first⟩ := (FlatDefaultChain.init im).word 116 (word b.risk.raw 197)
    (epoch b) (wordNat _ _) (by omega)
  obtain ⟨u,c,next⟩ := first.word 124 _ _ grossFit (by omega)
  obtain ⟨v,d,last⟩ := doubleAt next 132 _ 0 _ (highWord _ _ pendingFit) (by omega)
  refine ⟨v,?_,last⟩
  rw [FlatDefault.charge,show (116:Ptr) = UInt64.ofNat 116 by rfl,bind a,
    show (124:Ptr) = UInt64.ofNat 124 by rfl,bind c]
  exact d

theorem total (h : Chain s t p b.j.raw.data (charged b) 148) (w : Width b)
    (acc : accounting b) (room : room b) (enc : join (low b) (high b) = face b) :
    ∃ u, FlatDefault.totals p (atom b) (returned b) (low b) (high b) t = .ok () u ∧
      Chain s u p b.j.raw.data (accumulated b) 204 := by
  have sz := w.j
  obtain ⟨u,a,first⟩ := h.add 148 _ _ _ (FlatDefaultTests.atomValue acc).1 (by omega) room.2.2.1
  obtain ⟨v,c,next⟩ := first.add 164 _ _ _ (FlatDefaultTests.atomValue acc).2 (by omega) room.2.2.2.1
  obtain ⟨y,d,last⟩ := next.add 180 _ _ _ enc (by omega) room.2.2.2.2
  obtain ⟨z,e,fin⟩ := last.bump 196 sz room.2.1
  refine ⟨z,?_,fin⟩
  rw [FlatDefault.totals,show (148:Ptr) = UInt64.ofNat 148 by rfl,bind a,
    show (164:Ptr) = UInt64.ofNat 164 by rfl,bind c,
    show (180:Ptr) = UInt64.ofNat 180 by rfl,bind d]
  exact e

end Program.FlatDefaultJournal
