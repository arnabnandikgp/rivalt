import MakerInitRule

namespace Program.MakerShapeWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x y : Bytes} {k l d i count : Nat}

def Same (x y : Bytes) (k l : Nat) := (x.drop k).take 429 = (y.drop l).take 429

variable (h : Same x y k l)
include h

theorem read (i n : Nat) (fit : i+n ≤ 429) :
    Wire.read x (k+i) n = Wire.read y (l+i) n := by
  have eq := congrArg (fun a : Bytes => Wire.read a i n) h
  simp only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ 429-i),
    List.drop_drop] at eq
  exact eq

theorem block (d : Nat) (base : d ≤ 237) (i : Nat) (hi : i < 8) :
    region x (k+d) i = region y (l+d) i := by
  simp only [region,Nat.add_assoc]
  rw [read h (d+24*i) 8 (by omega),read h (d+(24*i+8)) 8 (by omega),
    read h (d+(24*i+16)) 8 (by omega)]

theorem first (base : d ≤ 237) (hi : i < 8) :
    start x (k+d) i = start y (l+d) i := by
  rw [start,start,block h d base (i-1) (by omega)]

theorem endPrice (base : d ≤ 237) (hi : i < 8) :
    last x (k+d) i = last y (l+d) i := by
  rw [last,last,first h base hi,block h d base i hi]

theorem used (base : d ≤ 237) (hi : i < 8) :
    Active x (k+d) i ↔ Active y (l+d) i := by
  simp only [Active,first h base hi,endPrice h base hi,block h d base i hi,
    endPrice h base (i := i-1) (by omega)]

theorem ladder (d : Nat) (base : d ≤ 237) :
    Ladder x (k+d) count ↔ Ladder y (l+d) count := by
  apply and_congr_right'
  apply forall_congr'
  intro j
  apply forall_congr'
  intro hj
  simp only [used h base hj,block h d base j hj]

theorem valid (a : k+429 ≤ x.length) (b : l+429 ≤ y.length) :
    Valid x k ↔ Valid y l := by
  have mode : Wire.read x k 1 = Wire.read y l 1 := read h 0 1 (by decide)
  simp only [Valid,a,b,mode,RiskWire.signed,read h 1 2 (by decide),read h 3 8 (by decide),
    read h 11 8 (by decide),read h 19 8 (by decide),read h 27 8 (by decide),read h 35 8 (by decide),
    read h 43 1 (by decide),read h 44 1 (by decide),ladder h 45 (by decide),ladder h 237 (by decide)]

end Program.MakerShapeWire
