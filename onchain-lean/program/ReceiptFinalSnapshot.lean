import ReceiptFinalFields

namespace Program.ReceiptFinalSnapshot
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

theorem price : val Pair.priceCap = 10^21 := by rfl

theorem dustTest (bound : val x ≤ 10^21) :
    x.dust % 1000000 = 0 ↔ val x % 1000000 = 0 := by
  have h := (division (x:=x) (by omega)).2
  rw [←UInt64.toNat_inj,UInt64.toNat_zero,UInt64.toNat_mod,h,
    show (1000000:Ptr).toNat = 1000000 by rfl]
  omega

theorem snapshotChecked (h : Field s p r 370) :
    ReceiptFinalInterval.snapshot p s = .ok () t ↔ snapshot r ∧ t = s := by
  have v154 : val (piece s p 154) = amount r 154 := h.value 154
  have n170 : num (piece s p 170) = signed r 170 := h.signedVal 170
  have d186 : (s.readU16 (p+186)).toNat = Wire.read r.raw.data 186 2 := h.two 186
  have d188 : (s.readU16 (p+188)).toNat = Wire.read r.raw.data 188 2 := h.two 188
  simp only [ReceiptFinalInterval.snapshot,ReceiptFinalFields.read,readHalf,requireStep,
    require_ok_iff,Bool.and_eq_true,notZero,notLess,ReceiptFinalMath.abs,decide_eq_true_eq,
    beq_iff_eq,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,UInt16.toNat_toUInt64,
    show (10000:Ptr).toNat = 10000 by rfl,price,v154,n170,d186,d188,
    snapshot,ReceiptFinalHistorical.price,index,initial,maintenance,maxPrice,and_assoc]
  by_cases fit : amount r 154 ≤ 10^21
  · rw [dustTest (by rw [v154];exact fit),v154]
    by_cases eq : t = s <;> simp only [eq,and_false,and_true] <;> omega
  · omega

theorem cellBound (x : Pair) (a : Ptr) :
    (x.hi = 0 ∧ a ≤ x.lo ∧ x.lo ≤ 100000000) ↔
    a.toNat ≤ val x ∧ val x ≤ 100000000 := by
  rw [←UInt64.toNat_inj,UInt64.toNat_zero,UInt64.le_iff_toNat_le,UInt64.le_iff_toNat_le,
    show (100000000:Ptr).toNat = 100000000 by rfl,val,WideValue.join]
  omega

theorem cellChecked (h : Field s p r 370) :
    ReceiptFinalInterval.cell p s = .ok () t ↔ cell r ∧ t = s := by
  have n226 : num (piece s p 226) = signed r 226 := h.signedVal 226
  have f214 : (s.readU32 (p+214)).toNat = Wire.read r.raw.data 214 4 := h.four 214
  have w218 : (s.readU64 (p+218)).toNat = atoms r 218 := h.eight 218
  simp only [ReceiptFinalInterval.cell,ReceiptFinalFields.read,readFour,load,require_ok_iff,
    Bool.and_eq_true,decide_eq_true_eq,bne_iff_ne,beq_iff_eq,and_assoc]
  have withState (x : Pair) (n : Ptr) :
      (x.hi = 0 ∧ n ≤ x.lo ∧ x.lo ≤ 100000000 ∧ t = s) ↔
      n.toNat ≤ val x ∧ val x ≤ 100000000 ∧ t = s := by
    simp only [←and_assoc]
    exact and_congr_left' ((and_assoc).trans (cellBound x n))
  rw [withState]
  simp only [GT.gt,UInt64.lt_iff_toNat_lt,ne_eq,←UInt64.toNat_inj,UInt64.toNat_zero,
    UInt32.toNat_toUInt64,ReceiptFinalMath.abs,n226,w218,f214,members,qty]

end Program.ReceiptFinalSnapshot
