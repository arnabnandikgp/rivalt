import FlatDefaultJournal

namespace Program.FlatDefaultAdjust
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

def debit (p n : Ptr) : SolanaM Unit := do
  storeU64 p 76 ((← loadU64 p 76)-n)
  FlatDefault.step p 84

def credit (p n : Ptr) : SolanaM Unit := do
  storeU64 p 60 ((← loadU64 p 60)+n)
  FlatDefault.step p 68

theorem adjust :
    FlatDefault.adjust p p0 n = (do debit p n;credit p0 n : SolanaM Unit) := by
  simp only [debit,credit,FlatDefault.adjust,GovernRole.assoc]

theorem clear :
    FlatDefault.clear p p0 p1 = (do
      FlatDefaultWriteWords.clear p0
      FlatDefault.step p1 108
      FlatDefault.step p 101 : SolanaM Unit) := by
  simp only [FlatDefaultWriteWords.clear,FlatDefault.clear,GovernRole.assoc]

theorem debited (im : BytesAt s p b.i.raw.data) (w : Width b) (acc : accounting b)
    (ok : room b) :
    ∃ t, debit p (difference b) s = .ok () t ∧
      Chain s t p b.i.raw.data (result b).i.raw.data 92 := by
  have fit := Nat.le_trans (residues acc).2.2.2.2 acc.2.2.2.1.1
  have eq : (difference b).toNat = net b := FlatDefaultBudget.netFit acc
  have size := w.i
  have read : s.readU64 (p+76) = word b.i.raw 76 := OwnerRead.wordAt im 76 (by omega)
  have val : (word b.i.raw 76 - difference b).toNat = funded b - net b := by
    rw [minus (by rw [eq,wordNat];exact fit),eq,wordNat]
  obtain ⟨u,a,h⟩ := (FlatDefaultChain.init im).word 76 _ _ val (by omega)
  obtain ⟨t,c,last⟩ := h.bump 84 size ok.1
  refine ⟨t,?_,last⟩
  rw [debit,load,read,show (76:Ptr) = UInt64.ofNat 76 by rfl,bind a]
  exact c

theorem settledFit (ok : counters b) : settled b + net b ≤ cap := by
  have := ok.1
  change SweepFeesRule.active b.cash + SweepFeesRule.posted b.cash + settled b + net b ≤ cap at this
  omega

theorem credited (im : BytesAt s p b.l.raw.data) (w : Width b) (acc : accounting b)
    (ok : counters b) :
    ∃ t, credit p (difference b) s = .ok () t ∧
      Chain s t p b.l.raw.data (result b).l.raw.data 76 := by
  have fit := Nat.lt_of_le_of_lt (settledFit ok) (by decide : cap < 2^64)
  have eq : (difference b).toNat = net b := FlatDefaultBudget.netFit acc
  have size := w.l
  have read : s.readU64 (p+60) = word b.l.raw 60 := OwnerRead.wordAt im 60 (by omega)
  have val : (word b.l.raw 60 + difference b).toNat = settled b + net b := by
    rw [plus (by rw [wordNat,eq];exact fit),eq,wordNat]
  obtain ⟨u,a,h⟩ := (FlatDefaultChain.init im).word 60 _ _ val (by omega)
  obtain ⟨t,c,last⟩ := h.bump 68 size ok.2.2.2.2
  refine ⟨t,?_,last⟩
  rw [credit,load,read,show (60:Ptr) = UInt64.ofNat 60 by rfl,bind a]
  exact c

theorem poolFit (acc : accounting b) : available b + face b < 2^128 := by
  have small := acc.2.1.1
  have max := acc.2.2.1
  unfold cap scale at max
  omega

theorem increased (im : BytesAt s p b.pool.raw.data) (w : Width b) (acc : accounting b)
    (ok : counters b) (enc : join (low b) (high b) = face b) :
    ∃ t, FlatDefault.available p (low b) (high b) s = .ok () t ∧
      Chain s t p b.pool.raw.data (result b).pool.raw.data 88 := by
  have size := w.pool
  obtain ⟨u,a,h⟩ := (FlatDefaultChain.init im).add 48 _ _ _ enc (by omega) (poolFit acc)
  obtain ⟨t,c,last⟩ := h.bump 80 size ok.2.2.2.1
  refine ⟨t,?_,last⟩
  rw [FlatDefault.available,show (48:Ptr) = UInt64.ofNat 48 by rfl,bind a]
  exact c

end Program.FlatDefaultAdjust
