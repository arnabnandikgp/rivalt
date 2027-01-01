import CohortCloseDrawLimit
import CohortCloseDrawRoom
import LaneEndPrior
import FlatDefaultAdjust

namespace Program.CohortCloseDrawJournal
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseSettlement (budget gross journal)
open FlatDefaultRule (epoch limit available cap)
open LaneEndSigns (wordNat)
open SweepFeesMath (plus)
open CollectSequence (bind)
open FlatDefaultChain (Chain init)
variable {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s t u v : SvmState} {p : Ptr} {a d : Bytes} {i z : Nat}
open CohortCloseDrawInput (amount fits)
open CohortCloseDrawRoom (room)
open CohortCloseDrawLimit (decomposed)

/-- Rewriting a field with its current contents is byte-for-byte neutral,
including when earlier fields in this chain have already changed. -/
theorem stable (h : Chain s t p a d z) (fit : i+16 ≤ a.length) (order : z ≤ i) :
    put d i (encode 16 (Wire.read a i 16)) = d := by
  rw [← h.tail i 16 order,LaneEndPrior.restore _ _ _ (by rw [h.len];exact fit)]

theorem zero (h : Chain s t p a d z) (i : Nat) (fit : i+16 ≤ a.length)
    (order : z ≤ i := by decide) :
    ∃ u, FlatDefault.plus (p+UInt64.ofNat i) 0 0 t = .ok () u ∧ Chain s u p a d (i+16) := by
  have lt := CohortCloseDrawRoom.limit h.out.data i (by rw [h.len];exact fit)
  rw [h.tail i 16 order] at lt
  obtain ⟨u,op,out⟩ := h.add i 0 0 0 rfl fit lt order
  rw [Nat.add_zero,stable h fit order] at out
  exact ⟨u,op,out⟩

def charged (b : CohortCloseRule.Bundle) (k : CohortClosePlan.Quote) :=
  put (put b.j.raw.data 116 (encode 8 (epoch b.cash))) 124 (encode 8 (gross b k))

theorem charge (im : BytesAt s p b.j.raw.data) (wj : 204 ≤ b.j.raw.data.length)
    (ok : budget b k) :
    ∃ t, FlatDefault.charge p (word b.risk.raw 197) (UInt64.ofNat (gross b k))
      (word b.j.raw 132) s = .ok () t ∧ Chain s t p b.j.raw.data (charged b k) 148 := by
  obtain ⟨charge,available⟩ := decomposed.mp ok
  have fit : (UInt64.ofNat (gross b k)).toNat = gross b k := by
    have := Nat.le_trans charge.2.2.2.2.2.2 charge.2.2.2.1
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt this (by decide : cap < 2^64))]
  have eq := FlatDefaultDebt.wide (a:=b.j.raw) im 132 (by omega)
  rw [CohortCloseDrawLimit.clean im wj available] at eq
  obtain ⟨t,a,first⟩ := (FlatDefaultChain.init im).word 116 (word b.risk.raw 197)
    (epoch b.cash) (wordNat _ _) (by omega)
  obtain ⟨u,c,next⟩ := first.word 124 _ _ fit (by omega)
  obtain ⟨v,d,last⟩ := FlatDefaultWriteWords.doubleAt next 132 _ _ _ eq (by omega)
  rw [stable next (by omega) (by decide)] at last
  refine ⟨v,?_,last⟩
  rw [FlatDefault.charge,show (116:Ptr) = UInt64.ofNat 116 by rfl,bind a,
    show (124:Ptr) = UInt64.ofNat 124 by rfl,bind c]
  exact d

theorem total (h : Chain s t p b.j.raw.data (charged b k) 148)
    (wj : 204 ≤ b.j.raw.data.length) (sz : k.draw ≤ cap) (ok : room b k) :
    ∃ u, FlatDefault.totals p (amount k) 0 0 0 t = .ok () u ∧
      Chain s u p b.j.raw.data (journal b k) 204 := by
  obtain ⟨u,a,first⟩ := h.add 148 (amount k) 0 k.draw
    ((FlatDefaultTests.zeroHigh _).trans (fits sz)) (by omega) ok.2.2
  obtain ⟨v,c,next⟩ := zero first 164 (by omega)
  obtain ⟨y,d,last⟩ := zero next 180 (by omega)
  obtain ⟨z,e,fin⟩ := last.bump 196 wj ok.2.1
  refine ⟨z,?_,fin⟩
  rw [FlatDefault.totals,show (148:Ptr) = UInt64.ofNat 148 by rfl,bind a,
    show (164:Ptr) = UInt64.ofNat 164 by rfl,bind c,
    show (180:Ptr) = UInt64.ofNat 180 by rfl,bind d]
  exact e

end Program.CohortCloseDrawJournal
