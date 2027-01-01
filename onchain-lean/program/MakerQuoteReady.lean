import MakerQuoteDelta
import MakerShapeRead

namespace Program.MakerQuoteReady
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order capacity base priced marginal)
open MakerQuoteLot (origin count)
open MakerRegionInput (ptr)
open MakerShape (Valid Ladder depth)
variable {x : Bytes} {o : Order} {j : Nat} {s : SvmState} {p : Ptr}

structure Admitted (x : Bytes) (o : Order) : Prop where
  shape : Valid x 190
  active : Wire.read x 190 1 ≠ 0
  side : o.side ≤ 1
  low : 1 ≤ o.anchor
  high : o.anchor ≤ 1000000
  inventory : o.inventory.natAbs ≤ 100000000
  used : o.consumed ≤ 100000000
  positive : 0 < o.lots
  room : o.lots ≤ capacity x o

theorem criteria : MakerQuoteRule.valid x o = true ↔
    Admitted x o ∧ priced (marginal x o 0) = true ∧ priced (marginal x o (o.lots-1)) = true := by
  simp only [MakerQuoteRule.valid,Bool.and_eq_true,decide_eq_true_eq,MakerShapeCheck.valid,bne_iff_ne]
  constructor
  · rintro ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨a,b⟩,c⟩,d⟩,e⟩,f⟩,g⟩,h⟩,i⟩,j⟩,k⟩
    exact ⟨⟨a,b,c,d,e,f,g,h,i⟩,j,k⟩
  · rintro ⟨⟨a,b,c,d,e,f,g,h,i⟩,j,k⟩
    exact ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨a,b⟩,c⟩,d⟩,e⟩,f⟩,g⟩,h⟩,i⟩,j⟩,k⟩

def start (x : Bytes) (o : Order) := (origin x o+200000000).toNat

variable (h : Admitted x o)
include h

theorem ladder : Ladder x (base o) (count x o) := by
  obtain ⟨_,_,_,_,_,_,_,_,_,bid,ask⟩ := h.shape
  unfold base count
  split
  · exact ask
  · exact bid

theorem width : base o+192 ≤ x.length := by
  have lo : 619 ≤ x.length := h.shape.1
  unfold base
  split <;> omega

theorem room : o.consumed+o.lots ≤ depth x (base o) (count x o) ∧
    depth x (base o) (count x o) ≤ 100000000 := by
  have left : capacity x o ≤ depth x (base o) (count x o) - o.consumed :=
    Nat.min_le_left _ _
  have pos := h.positive
  have cap := h.room
  exact ⟨by omega,(MakerShape.bounded (ladder h)).1⟩

theorem distance (le : j ≤ o.lots) :
    -200000000 ≤ origin x o + j ∧ origin x o + j ≤ 300000000 ∧
    start x o+j ≤ 500000000 ∧ ((start x o+j : Nat) : Int)-200000000 = origin x o+j := by
  have cap := room h
  have tar : (RiskWire.signed x 193 8).natAbs ≤ 100000000 := h.shape.2.2.2.1
  have inv := h.inventory
  unfold start
  simp only [origin]
  split <;> omega

theorem limits (lt : j < o.lots) :
    -1000000000000 ≤ marginal x o j ∧ marginal x o j ≤ 1000000000000 := by
  have pos : 0 < Wire.read x 201 8 := h.shape.2.2.2.2.1.1
  have tick : Wire.read x 209 8 ≤ 1000 := h.shape.2.2.2.2.2.1
  obtain ⟨lo,hi,_⟩ := distance h (Nat.le_of_lt lt)
  have skew := MakerQuoteDelta.impact (step := Wire.read x 201 8) tick lo hi
  have cap := room h
  have off := MakerQuoteSlope.limit (ladder h) (show o.consumed+j < _ by omega)
  have anchor := h.high
  rw [MakerQuoteLot.price pos]
  unfold MakerQuoteLot.adjustment
  split <;> omega

theorem reads (im : BytesAt s p x) :
    (s.readU64 (ptr p 190+11)).toNat = Wire.read x 201 8 ∧
    (s.readU64 (ptr p 190+19)).toNat = Wire.read x 209 8 := by
  have lo : 619 ≤ x.length := h.shape.1
  rw [show ptr p 190+11 = ptr p 201 from MakerShapeRead.shift p 190 11,
    show ptr p 190+19 = ptr p 209 from MakerShapeRead.shift p 190 19]
  exact ⟨read64 im _ (by omega),read64 im _ (by omega)⟩

end Program.MakerQuoteReady
