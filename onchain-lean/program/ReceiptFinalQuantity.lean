import ReceiptFinalBreach

namespace Program.ReceiptFinalQuantity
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

open ReceiptFinalInterval (byQty)
open ReceiptFinalBreach (ceilPair markPair)
abbrev maxAbs : Nat := 10^30 + 10^21
abbrev extent : Nat := maxAbs * 100000000

theorem product {a b : Int} {c d : Nat} (l : a.natAbs ≤ c) (u : b.natAbs ≤ d) :
    (a*b).natAbs ≤ c*d := by
  rw [Int.natAbs_mul]
  exact Nat.mul_le_mul l u

theorem applied (fit : (num x).natAbs ≤ maxAbs) (small : (num y).natAbs ≤ 100000000) :
    num (byQty x y) = num y * num x := by
  have lo := (loVal (x:=y.abs) (by rw [ReceiptFinalMath.abs];omega)).2
  rw [ReceiptFinalMath.abs] at lo
  have a : (num x * y.abs.lo.toNat).natAbs < 2^127 := by
    rw [lo,Int.natAbs_mul,Int.natAbs_natCast]
    exact Nat.lt_of_le_of_lt (Nat.mul_le_mul fit small) (by decide)
  have l := times a
  simp only [byQty,Pair.choose,select,negative]
  split
  · rw [negated (by rw [l];exact a),l,lo,Int.ofNat_natAbs_of_nonpos (by omega),
      Int.mul_neg,Int.neg_neg,Int.mul_comm]
  · rw [l,lo,Int.ofNat_natAbs_of_nonneg (by omega),Int.mul_comm]

def lo (s : SvmState) (p : Ptr) :=
  byQty (ReceiptFinalEndpoint.bottom s p) (piece s p 226)
def hi (s : SvmState) (p : Ptr) :=
  byQty (ceilPair s p) (piece s p 226)
def refValue (s : SvmState) (p : Ptr) :=
  byQty (markPair s p) (piece s p 226)
def current (s : SvmState) (p : Ptr) :=
  (refValue s p).sub (piece s p 242)
def floor (s : SvmState) (p : Ptr) :=
  (refValue s p).sub (Pair.select (piece s p 226).negative (lo s p) (hi s p))
def ceiling (s : SvmState) (p : Ptr) :=
  (refValue s p).sub (Pair.select (piece s p 226).negative (hi s p) (lo s p))

structure Before (s : SvmState) (p : Ptr) (r : Row) : Prop where
  field : Field s p r 370
  snapshot : ReceiptFinalHistorical.snapshot r
  qtyBound : (qty r).natAbs ≤ 100000000
  endpoints : ReceiptFinalHistorical.endpoints r

namespace Before
variable (a : Before s p r)
include a

theorem sign : (piece s p 226).negative = true ↔ qty r < 0 := by
  rw [negative,show num (piece s p 226) = qty r from a.field.signedVal 226]

theorem lowerVal : num (lo s p) = qty r * lower r := by
  have q : num (piece s p 226) = qty r := a.field.signedVal 226
  have l := ReceiptFinalEndpoint.decoded a.field a.endpoints
  rw [lo,applied (by rw [l];exact Nat.le_trans a.endpoints.2.2 (by decide))
        (by rw [q];exact a.qtyBound),l,q]

theorem upperVal : num (hi s p) = qty r * upper r := by
  have q : num (piece s p 226) = qty r := a.field.signedVal 226
  have h := ReceiptFinalBreach.ceilValue a.field a.endpoints
  rw [hi,applied (by rw [h];exact ReceiptFinalBreach.upperRange a.endpoints)
        (by rw [q];exact a.qtyBound),h,q]

theorem reference : num (refValue s p) = qty r * mark r := by
  have q : num (piece s p 226) = qty r := a.field.signedVal 226
  have h := ReceiptFinalBreach.markValue a.field a.snapshot
  rw [refValue,applied (by rw [h];exact Nat.le_trans (ReceiptFinalBreach.range a.snapshot) (by decide))
        (by rw [q];exact a.qtyBound),h,q]

theorem bounds :
    (qty r * lower r).natAbs ≤ extent ∧ (qty r * upper r).natAbs ≤ extent ∧
    (qty r * mark r).natAbs ≤ 2*10^29 := by
  rw [Int.mul_comm (qty r) (lower r),Int.mul_comm (qty r) (upper r)]
  exact ⟨product (Nat.le_trans a.endpoints.2.2 (by decide)) a.qtyBound,
    product (ReceiptFinalBreach.upperRange a.endpoints) a.qtyBound,
    by have := product a.qtyBound (ReceiptFinalBreach.range a.snapshot); exact this⟩

theorem intervalChecked :
    (if (piece s p 226).negative then
      (hi s p).slt (piece s p 242) && !((lo s p).slt (piece s p 242)) else
      !((piece s p 242).slt (lo s p)) && (piece s p 242).slt (hi s p)) = true ↔ interval r := by
  have w : num (piece s p 242) = weight r := a.field.signedVal 242
  simp only [a.sign,interval]
  split <;> simp only [Bool.and_eq_true,less,notBelow,a.lowerVal,a.upperVal,w]

theorem currentVal (i : interval r) : num (current s p) = qty r * mark r - weight r := by
  have w : num (piece s p 242) = weight r := a.field.signedVal 242
  obtain ⟨l,h,d⟩ := a.bounds
  unfold extent maxAbs at l h
  rw [current,subtracts (by rw [a.reference,w];unfold interval at i;split at i <;> omega),
    a.reference,w]

theorem extrema :
    num (floor s p) = bottom r ∧ num (ceiling s p) = top r := by
  obtain ⟨l,h,d⟩ := a.bounds
  unfold extent maxAbs at l h
  simp only [floor,ceiling,select,a.sign,bottom,top]
  split <;> constructor <;> rw [subtracts (by
    simp only [a.reference,a.lowerVal,a.upperVal] <;> omega)] <;>
    simp only [a.reference,a.lowerVal,a.upperVal]

end Before

end Program.ReceiptFinalQuantity
