import FlatDefaultScale
import CollectCoefficient

namespace Program.FlatDefaultDebt
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open WideValue (join)
open FlatDefaultPlan (loFace hiFace)
open WideDivide (pack)
open FundSigned (signed)
open LaneEndSigns (wordNat)

theorem wide {a : Raw} (im : BytesAt s p a.data) (i : Nat) (fit : i+16 ≤ a.data.length) :
    join (word a i) (word a (i+8)) = Wire.read a.data i 16 := by
  rw [ObservePrice.wide im i fit,OwnerRead.wordAt im i (by omega),
      OwnerRead.wordAt im (i+8) (by omega)]
  rfl

theorem pair {a : Raw} (im : BytesAt s p a.data) (i : Nat) (fit : i+16 ≤ a.data.length) :
    signed (join (word a i) (word a (i+8))) = RiskWire.signed a.data i 16 := by
  rw [FundSigned.pair,ActivateBounds.signed im i fit,OwnerRead.wordAt im i (by omega),
    OwnerRead.wordAt im (i+8) (by omega)]

def low (b : Bundle) := loFace (word b.ip.raw 97) (word b.ip.raw 113)
def high (b : Bundle) :=
  hiFace (word b.ip.raw 97) (word b.ip.raw 105) (word b.ip.raw 113) (word b.ip.raw 121)

theorem negate (x : Int) :
    (2^128 - pack x) % 2^128 = pack (-x) := by
  unfold pack
  omega

theorem encoded (x a y d : Ptr) :
    join (loFace x y) (hiFace x a y d) =
    pack (-(signed (join x a)+signed (join y d))) := by
  rw [loFace,hiFace,FlatDefaultPlan.hiSum,WideValue.neg,WideValue.add,← negate,← FundSigned.sum,
    FundSigned.valid _ (WideValue.bound ..),FundSigned.valid _ (WideValue.bound ..)]

theorem encodedDebt (im : BytesAt s p b.ip.raw.data) (width : 157 ≤ b.ip.raw.data.length) :
    join (low b) (high b) = pack (-(trading b+funding b)) := by
  rw [trading,funding,←pair (a:=b.ip.raw) im 97 (by omega),
    ←pair (a:=b.ip.raw) im 113 (by omega)]
  exact encoded _ _ _ _

abbrev deficit (x y : Ptr) := y < 0x8000000000000000 && (x != 0 || y != 0)

theorem nonzero (x y : Ptr) :
    deficit x y = true ↔ 0 < signed (join x y) := by
  have := x.toNat_lt
  have := y.toNat_lt
  simp only [deficit, Bool.and_eq_true,Bool.or_eq_true,bne_iff_ne,decide_eq_true_eq,
    UInt64.lt_iff_toNat_lt,ne_eq,←UInt64.toNat_inj,UInt64.toNat_zero,join,signed,
    show (0x8000000000000000:Ptr).toNat = 2^63 by rfl]
  by_cases h : x.toNat + 2^64*y.toNat < 2^127 <;> simp only [h,ite_true,ite_false] <;> omega

theorem positive (encoded : join (low b) (high b) = pack (-(trading b+funding b))) (ok : valid b) :
    deficit (low b) (high b) = true ↔ 0 < face b := by
  rw [nonzero,encoded,FundSigned.representable _ (by unfold valid at ok;omega),face]
  omega

theorem exactDebt (encoded : join (low b) (high b) = pack (-(trading b+funding b)))
    (ok : valid b) (debt : 0 < face b) : join (low b) (high b) = face b := by
  rw [encoded]
  unfold valid at ok
  unfold face at *
  unfold pack
  omega

theorem emptyPair (x y : Ptr) :
    (x = 0 ∧ y = 0) ↔ join x y = 0 := by
  simp only [←UInt64.toNat_inj,UInt64.toNat_zero,join]
  omega

theorem beforeSign (x y : Ptr) :
    y < 0x8000000000000000 ↔ join x y < 2^127 := by
  have := x.toNat_lt
  rw [UInt64.lt_iff_toNat_lt,show (0x8000000000000000:Ptr).toNat = 2^63 by rfl,join]
  omega

theorem capDebt (enc : join (low b) (high b) = face b) :
    FlatDefaultPlan.limited (low b) (high b) = true ↔ face b ≤ cap*scale := by
  rw [FlatDefaultScale.limited,enc]

theorem atomCount (enc : join (low b) (high b) = face b) (max : face b ≤ cap*scale) :
    (FlatDefaultPlan.draw (low b) (high b)).toNat = draw b := by
  rw [FlatDefaultScale.draw (by rw [enc];exact max),enc]

theorem leftover (enc : join (low b) (high b) = face b) (max : face b ≤ cap*scale)
    (small : prior b < scale) (clean : word b.j.raw 140 = 0)
    (old : join (word b.j.raw 132) (word b.j.raw 140) = prior b) :
    (FlatDefaultPlan.owed (low b) (high b) (word b.j.raw 132)).toNat = owed b := by
  rw [clean,join,UInt64.toNat_zero,Nat.mul_zero,Nat.add_zero] at old
  rw [FlatDefaultScale.owed (by rw [enc];exact max) (by rw [old];exact small),enc,old]

end Program.FlatDefaultDebt
