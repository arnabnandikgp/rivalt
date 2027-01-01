import MakerQuoteGross

namespace Program.MakerQuoteRoom
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order base capacity)
open MakerQuoteLot (count)
open MakerShape (Valid depth)
open MakerQuoteWord (word)
variable {x : Bytes} {o : Order} {side inventory cap : Ptr} {mode : UInt8}

def limit (x : Bytes) (o : Order) :=
  if o.side = 0 then Wire.read x 225 8 else Wire.read x 217 8

def credit (x : Bytes) (o : Order) : Int :=
  let room := if Wire.read x 190 1 = 3 then 0 else limit x o
  if o.side = 0 then (room : Int) + o.inventory else (room : Int) - o.inventory

theorem exact (x : Bytes) (o : Order) :
    capacity x o = min (depth x (base o) (count x o) - o.consumed) (credit x o).toNat := by
  simp only [capacity,depth,count,credit,limit]
  split <;> split <;> split <;> omega

theorem bounded (shape : Valid x 190) (hold : o.inventory.natAbs ≤ 100000000) :
    -100000000 ≤ credit x o ∧ credit x o ≤ 200000000 := by
  have short : Wire.read x 225 8 ≤ 100000000 := shape.2.2.2.2.2.2.2.1
  have long : Wire.read x 217 8 ≤ 100000000 := shape.2.2.2.2.2.2.1
  simp only [credit,limit]
  split <;> split <;> omega

def headroom (side inventory cap : Ptr) (mode : UInt8) :=
  let bound := if mode == 3 then 0 else cap
  if side == 0 then bound+inventory else bound-inventory

theorem amount (which : side.toNat = o.side) (value : inventory.toBitVec.toInt = o.inventory)
    (balance : cap.toNat = limit x o) (kind : mode.toNat = Wire.read x 190 1) :
    headroom side inventory cap mode = word (credit x o) := by
  have a : (side == 0) = true ↔ o.side = 0 := by rw [beq_iff_eq,← UInt64.toNat_inj,which];rfl
  have b : (mode == 3) = true ↔ Wire.read x 190 1 = 3 := by
    rw [beq_iff_eq,← UInt8.toNat_inj,kind];rfl
  simp only [headroom,a,b,credit,← balance,← value]
  split <;> split <;>
    simp only [← MakerQuoteWord.add,← MakerQuoteWord.sub,MakerQuoteWord.unsigned,
      MakerQuoteWord.signed] <;> rfl

theorem permitted {z : Int} (lo : -100000000 ≤ z) (hi : z ≤ 200000000) :
    (0 < word z && word z ≤ 200000000) = true ↔ 0 < z.toNat := by
  simp [UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,MakerQuoteWord.value]
  omega

theorem inventoryBound (v : Ptr) :
    v + 100000000 ≤ 200000000 ↔ v.toBitVec.toInt.natAbs ≤ 100000000 := by
  rw [UInt64.le_iff_toNat_le,UInt64.toNat_add,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,
    show (100000000:Ptr).toNat = 100000000 by rfl,
    show (200000000:Ptr).toNat = 200000000 by rfl]
  have := v.toNat_lt
  split <;> omega

end Program.MakerQuoteRoom
