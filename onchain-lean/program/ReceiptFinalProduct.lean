import ReceiptFinalFields

namespace Program.ReceiptFinalProduct
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath
open ReceiptFinalHistorical
open ReceiptFinalFields
open SweepFeesEligible (load readByte requireStep)
open FlatDefaultEligibility (readHalf)
open CollectSequence (bind)
variable {r g : Row} {s t u : SvmState} {p z : Ptr} {x y : Pair}

abbrev long (x y : Pair) := Pair.select (x.hi == 0) y x
abbrev short (x y : Pair) := if x.hi == 0 then x.lo else y.lo
abbrev product (x y : Pair) := (long x y).times (short x y)

theorem toWord (x : Pair) (h : x.hi = 0) : val x = x.lo.toNat := by
  rw [val,WideValue.join,h,UInt64.toNat_zero,Nat.mul_zero,Nat.add_zero]

theorem factors (one : x.hi = 0 ∨ y.hi = 0) :
    val (long x y) * (short x y).toNat = val x * val y := by
  unfold long short
  rw [select]
  by_cases h : x.hi = 0
  · simp only [beq_iff_eq,h,ite_true]
    rw [toWord x h,Nat.mul_comm]
  · simp only [beq_iff_eq,h,ite_false]
    rw [toWord y (one.resolve_left h)]

theorem check :
    (((x.hi == 0 || y.hi == 0) && (long x y).fits (short x y)) = true ∧
      (!Pair.tickCap.lt (product x y)) = true) ↔ val x * val y ≤ 10^30 := by
  simp only [Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,validFit,notLess,
    show val Pair.tickCap = 10^30 by rfl,product,ReceiptFinalMath.mul]
  constructor
  · rintro ⟨⟨one,h⟩,le⟩
    rw [Nat.mod_eq_of_lt h,factors one] at le
    exact le
  · intro h
    have one : x.hi = 0 ∨ y.hi = 0 := by
      by_cases a : val x < 2^64
      · exact .inl (splitHi a)
      · by_cases b : val y < 2^64
        · exact .inr (splitHi b)
        · have := Nat.mul_le_mul (Nat.le_of_not_lt a) (Nat.le_of_not_lt b)
          omega
    rw [factors one,Nat.mod_eq_of_lt (by omega : val x*val y < 2^128)]
    exact ⟨⟨one,by omega⟩,h⟩

theorem computed (fit : val x * val y ≤ 10^30) : val (product x y) = val x * val y := by
  have c := check.mpr fit
  simp only [Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq] at c
  rw [product,ReceiptFinalMath.mul,factors c.1.1,Nat.mod_eq_of_lt (by omega)]

theorem signProduct (fit : (num x).natAbs * val y ≤ 10^30) :
    num ((product x.abs y).choose x.negative) = num x * val y := by
  have a := computed (x:=x.abs) (y:=y) (by rw [ReceiptFinalMath.abs];exact fit)
  rw [ReceiptFinalMath.abs] at a
  have b := ReceiptFinalMath.nat (product x.abs y) (by omega)
  rw [a] at b
  simp only [Pair.choose,select,negative]
  split
  · rename_i neg
    rw [negated (by omega),b,Int.natCast_mul,Int.ofNat_natAbs_of_nonpos (by omega),
      Int.neg_mul,Int.neg_neg]
  · rename_i pos
    rw [b,Int.natCast_mul,Int.ofNat_natAbs_of_nonneg (by omega)]

theorem boundSign (x : Ptr) :
    num (Pair.signed x) = if 2 * x.toNat < 2^64 then (x.toNat : Int) else (x.toNat : Int)-2^64 := by
  have := x.toNat_lt
  simp only [Pair.signed,num,val,WideValue.join,FundSigned.signed,
    UInt64.lt_iff_toNat_lt,show (0x8000000000000000:Ptr).toNat = 2^63 by rfl]
  split <;> simp only [UInt64.toNat_zero,show (0xffffffffffffffff:Ptr).toNat =
      18446744073709551615 by rfl] <;> split <;> split <;> omega

theorem tickValue (a b : Ptr) :
    num (((Pair.signed a).times 64).add (Pair.small b)) =
      num (Pair.signed a)*64 + b.toNat := by
  have l := a.toNat_lt
  have k := b.toNat_lt
  have signed := boundSign a
  have bound : (num (Pair.signed a)).natAbs ≤ 2^64 := by rw [signed];split <;> omega
  have under : (num (Pair.signed a) * ((64:Ptr).toNat:Int)).natAbs < 2^127 := by
    rw [show (64:Ptr).toNat = 64 by rfl]
    omega
  have mul := times under
  have v := small b
  have d := ReceiptFinalMath.nat (Pair.small b) (by omega)
  rw [show (64:Ptr).toNat = 64 by rfl] at mul
  rw [adds (by omega),mul,d,v];rfl

end Program.ReceiptFinalProduct
