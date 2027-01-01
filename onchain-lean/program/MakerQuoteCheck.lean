import MakerQuoteReady

namespace Program.MakerQuoteCheck
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order base priced marginal)
open MakerQuoteLot (origin adjustment)
open MakerQuoteWord (word)
open MakerQuoteReady (Admitted start)
open MakerRegionInput (ptr)
variable {x : Bytes} {o : Order} {j : Nat} {s : SvmState} {p side anchor : Ptr}

def decidePrice (s : SvmState) (x : Bytes) (o : Order) (j : Nat) : SvmStep Unit :=
  if priced (marginal x o j) then .ok () s else .err 6004 s

theorem combine (a d : Int) (side : Ptr) :
    (if side == 0 then word a + word d else word a - word d) =
    word (if side.toNat = 0 then a+d else a-d) := by
  simp only [beq_iff_eq,← UInt64.toNat_inj,show (0:Ptr).toNat = 0 by rfl]
  split
  · rw [MakerQuoteWord.add]
  · rw [MakerQuoteWord.sub]

theorem run (im : BytesAt s p x) (h : Admitted x o)
    (which : side.toNat = o.side) (face : anchor.toNat = o.anchor) (lt : j < o.lots) :
    MakerQuoteMath.checkPrice (ptr p (base o)) (UInt64.ofNat (o.consumed+j))
      (UInt64.ofNat (start x o+j)) (ptr p 190) side anchor s = decidePrice s x o j := by
  have grid := MakerQuoteGrid.spread im (MakerQuoteReady.width h) (MakerQuoteReady.ladder h)
    (UInt64.ofNat (o.consumed+j))
  have cap := MakerQuoteReady.room h
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),MakerQuoteWord.nat (MakerQuoteArea.spread _ _ _)] at grid
  obtain ⟨a,b⟩ := MakerQuoteReady.reads h im
  have step : 0 < Wire.read x 201 8 := h.shape.2.2.2.2.1.1
  obtain ⟨_,_,size,z⟩ := MakerQuoteReady.distance h (Nat.le_of_lt lt)
  have delta := MakerQuoteDelta.run (u := s.readU64 (ptr p 190+11)) (by rw [a];exact step)
    (UInt64.ofNat (start x o+j)) (s.readU64 (ptr p 190+19)) s
  rw [a,b,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),z] at delta
  have price : (if side == 0 then word o.anchor + word (adjustment x o j)
      else word o.anchor - word (adjustment x o j)) = word (marginal x o j) := by
    rw [combine,which,MakerQuoteLot.price step]
  have st : loadU64 (ptr p 190) 11 s = .ok (s.readU64 (ptr p 190+11)) s := rfl
  have tick : loadU64 (ptr p 190) 19 s = .ok (s.readU64 (ptr p 190+19)) s := rfl
  have low := MakerQuoteReady.limits h lt
  rw [MakerQuoteMath.checkPrice,MakerClock.bind grid,MakerClock.bind st,MakerClock.bind tick,
    MakerClock.bind delta]
  rw [MakerQuoteWord.add,← MakerQuoteWord.unsigned anchor,face]
  unfold adjustment at price
  rw [price,MakerQuoteWord.price low.1 low.2,decidePrice]
  cases priced (marginal x o j) <;> rfl

end Program.MakerQuoteCheck
