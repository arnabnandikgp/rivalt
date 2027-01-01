import MakerQuoteSpace

namespace Program.MakerQuoteCapacity
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order base capacity)
open MakerQuoteLot (count)
open MakerQuoteDepth (size balance endAt)
open MakerQuoteRoom (headroom credit)
open MakerQuoteSpace (enabled result)
open MakerShape (Valid depth)
open MakerRegionInput (ptr)
open MakerQuoteWord (word)
variable {x : Bytes} {o : Order} {s : SvmState} {p side inv used : Ptr}

def Eligible (x : Bytes) (o : Order) :=
  Wire.read x 190 1 ≠ 0 ∧ o.side ≤ 1 ∧ o.inventory.natAbs ≤ 100000000 ∧ o.consumed ≤ 100000000
  deriving Decidable

variable (im : BytesAt s p x) (h : Valid x 190)
    (which : side.toNat = o.side) (value : inv.toBitVec.toInt = o.inventory)
    (seen : used.toNat = o.consumed)

include im h which value seen in
theorem initial :
    enabled (s.readU8 (ptr p 190)) side inv used = true ↔ Eligible x o := by
  have mode := MakerQuoteDepth.mode im h
  have active : (s.readU8 (ptr p 190) != 0) = true ↔ Wire.read x 190 1 ≠ 0 := by
    rw [bne_iff_ne,Ne,← UInt8.toNat_inj,mode];rfl
  simp only [enabled,Bool.and_eq_true,active,decide_eq_true_eq,MakerQuoteRoom.inventoryBound,value,Eligible,and_assoc]
  simp only [UInt64.le_iff_toNat_le,which,seen,show (1:Ptr).toNat = 1 by rfl,
    show (100000000:Ptr).toNat = 100000000 by rfl]

theorem minWord (a b : Ptr) :
    (if a < b then a else b) = UInt64.ofNat (min a.toNat b.toNat) := by
  rw [Nat.min_def]
  split
  · next lt =>
    have := UInt64.lt_iff_toNat_lt.mp lt
    rw [ite_eq_left (by omega),UInt64.ofNat_toNat]
  · next ge =>
    rw [UInt64.lt_iff_toNat_lt] at ge
    split
    · have eq : a.toNat = b.toNat := by omega
      rw [eq,UInt64.ofNat_toNat]
    · rw [UInt64.ofNat_toNat]

include im h which value seen in
theorem complete :
    MakerQuote.capacity (ptr p 190) (ptr p (base o)) side inv used s =
      if Eligible x o ∧ 0 < capacity x o then .ok (UInt64.ofNat (capacity x o)) s
      else .err 6004 s := by
  have pre := initial im h which value seen
  have lad := MakerQuoteDepth.ladder h o
  obtain ⟨width,cap⟩ := MakerQuoteDepth.fields im h which
  have countOk : (0 < size s p side && size s p side ≤ 8) = true ↔ 0 < count x o := by
    simp only [Bool.and_eq_true,decide_eq_true_eq,UInt8.lt_iff_toNat_lt,UInt8.le_iff_toNat_le,width,
      show (0:UInt8).toNat = 0 by rfl,show (8:UInt8).toNat = 8 by rfl]
    exact ⟨And.left,fun ok => ⟨ok,lad.1⟩⟩
  rw [MakerQuoteSpace.run]
  simp only [MakerQuoteSpace.result,pre,countOk,MakerQuoteRoom.exact]
  by_cases on : Eligible x o
  case neg => simp [on]
  rw [ite_eq_left on]
  by_cases openSide : 0 < count x o
  case neg =>
    have zero : count x o = 0 := by omega
    simp [zero,depth]
  have amount := MakerQuoteRoom.amount which value cap (MakerQuoteDepth.mode im h)
  have bound := MakerQuoteRoom.bounded h on.2.2.1
  have endEq := MakerQuoteDepth.read im h which openSide
  rw [ite_eq_left openSide,amount]
  simp only [MakerQuoteRoom.permitted bound.1 bound.2]
  simp only [UInt64.lt_iff_toNat_lt (a := used),endEq,seen]
  split
  · next left =>
    have gt : used ≤ endAt s p side o :=
      UInt64.le_iff_toNat_le.mpr (by rw [endEq,seen];omega)
    split
    · next right =>
      have pos := MakerQuoteWord.small (x := credit x o) (by omega) (by omega)
      rw [ite_eq_left (And.intro on (by omega)),minWord,UInt64.toNat_sub_of_le _ _ gt,endEq,seen,
        show (word (credit x o)).toNat = (credit x o).toNat by omega]
    · rw [ite_eq_right (fun pair => by omega)]
  · rw [ite_eq_right (fun pair => by omega)]

end Program.MakerQuoteCapacity
