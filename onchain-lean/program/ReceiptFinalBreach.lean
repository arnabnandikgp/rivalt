import ReceiptFinalEndpoint

namespace Program.ReceiptFinalBreach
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

def markPair (s : SvmState) (p : Ptr) := (piece s p 154).sub (piece s p 170)
def ceilPair (s : SvmState) (p : Ptr) := (ReceiptFinalEndpoint.bottom s p).add (piece s p 138)
def shift (s : SvmState) (p : Ptr) := (piece s p 154).times (s.readU16 (p+188)).toUInt64
def loss (s : SvmState) (p : Ptr) := Pair.select (piece s p 226).negative
  ((ceilPair s p).sub (markPair s p)) ((markPair s p).sub (ReceiptFinalEndpoint.bottom s p))

theorem range (a : snapshot r) : (mark r).natAbs ≤ 2*10^21 := by
  have p := a.1
  have q := a.2.1
  have u := a.2.2.1
  unfold maxPrice at *
  unfold mark
  omega

theorem upperRange (a : endpoints r) : (upper r).natAbs ≤ 10^30 + 10^21 := by
  unfold endpoints maxPrice at a
  unfold upper
  omega

theorem markValue (h : Field s p r 370) (a : snapshot r) : num (markPair s p) = mark r := by
  have v154 : val (piece s p 154) = amount r 154 := h.value 154
  have n170 : num (piece s p 170) = signed r 170 := h.signedVal 170
  have le := a.2.1
  unfold ReceiptFinalHistorical.price maxPrice at le
  have pos := ReceiptFinalMath.nat (piece s p 154) (by omega)
  have ok := range a
  rw [markPair,subtracts (by rw [pos,v154,n170];exact Nat.lt_of_le_of_lt ok (by decide)),
    pos,v154,n170]

theorem ceilValue (h : Field s p r 370) (a : endpoints r) : num (ceilPair s p) = upper r := by
  have v138 : val (piece s p 138) = amount r 138 := h.value 138
  have le := a.2.1
  unfold ReceiptFinalHistorical.width maxPrice at le
  have pos := ReceiptFinalMath.nat (piece s p 138) (by omega)
  have ok := upperRange a
  rw [ceilPair,adds (by rw [ReceiptFinalEndpoint.decoded h a,pos,v138]; exact Nat.lt_of_le_of_lt ok (by decide)),
    ReceiptFinalEndpoint.decoded h a,pos,v138]

theorem shifted (h : Field s p r 370) (a : snapshot r) :
    num (shift s p) = price r * maintenance r := by
  have v154 : val (piece s p 154) = amount r 154 := h.value 154
  have d188 : (s.readU16 (p+188)).toNat = Wire.read r.raw.data 188 2 := h.two 188
  have le := a.2.1
  have mant := a.2.2.2.1
  unfold price maxPrice at le
  have pos := ReceiptFinalMath.nat (piece s p 154) (by omega)
  have fit : (price r * (maintenance r:Int)).natAbs < 2^127 := by
    rw [price,Int.natAbs_mul,Int.natAbs_natCast,Int.natAbs_natCast]
    exact Nat.lt_of_le_of_lt (Nat.mul_le_mul (by omega : amount r 154 ≤ 10^21) (Nat.le_of_lt mant)) (by decide)
  rw [shift,times (by rw [pos,v154,UInt16.toNat_toUInt64,d188];exact fit),
    pos,v154,UInt16.toNat_toUInt64,d188]

theorem scaled (h : Field s p r 370) (a : snapshot r) (b : endpoints r) :
    num ((loss s p).times 10000) =
      (if qty r < 0 then upper r - mark r else mark r - lower r)*10000 := by
  have n226 : num (piece s p 226) = signed r 226 := h.signedVal 226
  have ok := range a
  have l := b.2.2
  have u := upperRange b
  have val : num (loss s p) = if qty r < 0 then upper r - mark r else mark r - lower r := by
    simp only [loss,select,negative,n226,qty]
    split
    · rw [subtracts (by rw [ceilValue h b,markValue h a];omega),ceilValue h b,markValue h a]
    · rw [subtracts (by rw [markValue h a,ReceiptFinalEndpoint.decoded h b];omega),
        markValue h a,ReceiptFinalEndpoint.decoded h b]
  rw [times (by rw [val,show (10000:Ptr).toNat = 10000 by rfl];split <;> omega),val]
  rfl

theorem checked (h : Field s p r 370) (a : snapshot r) :
    ReceiptFinalInterval.breach p s = .ok () t ↔ breach r ∧ t = s := by
  simp only [ReceiptFinalInterval.breach,ReceiptFinalEndpoint.before h,ReceiptFinalFields.read,
    readHalf,require_ok_iff,notBelow,breach]
  rw [and_assoc (a:=endpoints r)]
  apply and_congr_right
  intro b
  rw [show num ((Pair.select (piece s p 226).negative
    (((ReceiptFinalEndpoint.bottom s p).add (piece s p 138)).sub
      ((piece s p 154).sub (piece s p 170))) (((piece s p 154).sub (piece s p 170)).sub
      (ReceiptFinalEndpoint.bottom s p))).times 10000) = _ from scaled h a b]
  exact and_congr_left' (by rw [← shifted h a];rfl)

end Program.ReceiptFinalBreach
