import ReceiptFinalWords
import FlatDefaultScale
import FundSigned

namespace Program.ReceiptFinalMath
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}

open ReceiptFinalWords (Pair)
open WideValue (join)
open WideDivide (pack)
open FundSigned (signed)
variable {x y z : Pair} {a b : Int} {k m i : Nat} {d : Bytes}

def val (x : Pair) := join x.lo x.hi
def num (x : Pair) := signed (val x)

theorem bounded (x : Pair) : val x < 2^128 := WideValue.bound ..

theorem nat (x : Pair) (le : val x < 2^127) : num x = (val x : Int) := by
  rw [num,signed,ite_eq_left le]

theorem same : x.same y = true ↔ val x = val y := by
  have := x.lo.toNat_lt
  have := y.lo.toNat_lt
  simp only [Pair.same,Bool.and_eq_true,beq_iff_eq,← UInt64.toNat_inj,val,join]
  omega

theorem zero : x.zero = true ↔ val x = 0 := WideValue.zero ..
theorem lt : x.lt y = true ↔ val x < val y := WideValue.lt ..
theorem negSign : x.negative = true ↔ 2^127 ≤ val x := by
  have := x.lo.toNat_lt
  rw [Pair.negative,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,
    show (0x8000000000000000:Ptr).toNat = 9223372036854775808 by rfl,val,join]
  omega

theorem negative : x.negative = true ↔ num x < 0 := by
  have := bounded x
  rw [negSign,num,signed]
  split <;> omega

theorem less : x.slt y = true ↔ num x < num y := by
  have a := bounded x
  have c := bounded y
  simp only [Pair.slt,beq_iff_eq]
  by_cases eq : x.negative = y.negative
  · have h := iff_of_eq (congrArg (· = true) eq)
    rw [negSign,negSign] at h
    rw [ite_eq_left eq,lt,num,num,signed,signed]
    split <;> split <;> omega
  · rw [ite_eq_right eq,negative]
    have ne : ¬(x.negative = true ↔ y.negative = true) := fun h => eq (Bool.eq_iff_iff.mpr h)
    rw [negative,negative] at ne
    omega

theorem toUInt (x : Pair) : pack (num x) = val x := FundSigned.valid _ (bounded x)
theorem eq : x.same y = true ↔ num x = num y := by
  rw [same]
  exact ⟨fun h => congrArg signed h,fun h => by rw [←toUInt x,←toUInt y,h]⟩

theorem isZero : x.zero = true ↔ num x = 0 := by
  rw [zero]
  constructor
  · intro h;rw [num,h];rfl
  · intro h;rw [←toUInt x,h];rfl

theorem notLess : (!x.lt y) = true ↔ val y ≤ val x := by
  rw [Bool.not_eq_true',← Bool.not_eq_true,lt,Nat.not_lt]

theorem notBelow : (!x.slt y) = true ↔ num y ≤ num x := by
  rw [Bool.not_eq_true',← Bool.not_eq_true,less,Int.not_lt]

theorem sum : val (x.add y) = (val x + val y) % 2^128 := WideValue.add ..
theorem sub : val (x.sub y) = (2^128 + val x - val y) % 2^128 := WideValue.sub ..
theorem neg : val x.neg = (2^128 - val x) % 2^128 := WideValue.neg ..
theorem mul : val (x.times n) = (val x * n.toNat) % 2^128 := WideValue.times ..

theorem addNat (fit : val x + val y < 2^128) : val (x.add y) = val x + val y := by
  rw [sum,Nat.mod_eq_of_lt fit]

theorem subNat (fit : val y ≤ val x) : val (x.sub y) = val x - val y := by
  have := bounded x
  rw [sub];omega

theorem adds (fit : (num x + num y).natAbs < 2^127) : num (x.add y) = num x + num y := by
  rw [num,sum,←toUInt x,←toUInt y,FundSigned.sum,FundSigned.representable _ fit]

theorem subtracts (fit : (num x - num y).natAbs < 2^127) :
    num (x.sub y) = num x - num y := by
  have a := bounded x
  have c := bounded y
  have packed : (2^128 + val x - val y) % 2^128 = pack (num x - num y) := by
    unfold pack num signed
    split <;> split <;> omega
  rw [num,sub,packed,FundSigned.representable _ fit]

theorem times (fit : (num x * n.toNat).natAbs < 2^127) :
    num (x.times n) = num x * n.toNat := by
  rw [num,mul,←toUInt x,FundSigned.product,FundSigned.representable _ fit]

theorem negated (fit : (num x).natAbs < 2^127) : num x.neg = -num x := by
  have := bounded x
  rw [num,neg]
  unfold num signed at *
  split <;> split <;> omega

theorem abs : val x.abs = (num x).natAbs := by
  have := bounded x
  unfold Pair.abs Pair.choose Pair.select
  by_cases h : x.negative = true
  · simp only [ite_eq_left h]
    change val x.neg = _
    rw [negSign] at h
    rw [neg,num,signed,ite_eq_right (by omega)]
    omega
  · simp only [ite_eq_right h]
    change val x = _
    rw [negSign] at h
    rw [nat x (by omega)]
    omega

theorem small (n : Ptr) : val (Pair.small n) = n.toNat := by
  rw [val,Pair.small,join];simp

theorem units (n : Ptr) :
    val (Pair.units n) = n.toNat * 10^12 := by
  have := n.toNat_lt
  rw [Pair.units,mul,small,show (1000000000000:Ptr).toNat = 10^12 by rfl,
      Nat.mod_eq_of_lt (by omega)]

theorem capped : x.limited = true ↔ val x ≤ 10^15 * 10^12 := FlatDefaultScale.limited

theorem division (fit : val x ≤ 10^15 * 10^12) :
    x.atoms.toNat = val x / 10^12 ∧ x.dust.toNat = val x % 10^12 :=
  FlatDefaultScale.divide fit

end Program.ReceiptFinalMath
