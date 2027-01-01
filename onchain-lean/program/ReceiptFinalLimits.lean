import ReceiptFinalQuantity

namespace Program.ReceiptFinalLimits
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

open ReceiptFinalQuantity
abbrev limit : Nat := 10^38 + 10^31
structure Ranges (r : Row) : Prop where
  bottom : (ReceiptFinalHistorical.bottom r).natAbs ≤ limit
  top : (ReceiptFinalHistorical.top r).natAbs ≤ limit
  equity : (ReceiptFinalHistorical.equity r).natAbs ≤ limit
  lesser : ReceiptFinalHistorical.bottom r ≤ ReceiptFinalHistorical.equity r
  greater : ReceiptFinalHistorical.equity r ≤ ReceiptFinalHistorical.top r

theorem ranges (pre : Before s p r) (valid : interval r)
    (eq : equity r = qty r * mark r - weight r) : Ranges r := by
  obtain ⟨l,u,m⟩ := pre.bounds
  unfold extent maxAbs at l u
  unfold interval at valid
  split at valid <;> rename_i h <;> constructor <;>
    simp only [top,bottom,limit,eq,h,ite_true,ite_false] <;> omega

theorem minimum (h : 0 ≤ num x) (k : 0 ≤ num y) :
    (val (Pair.select (x.lt y) x y) : Int) = min (num x) (num y) := by
  have a : num x = (val x:Int) := ReceiptFinalMath.nat x (by
    have c := (negative (x:=x)).symm.trans negSign;omega)
  have b : num y = (val y:Int) := ReceiptFinalMath.nat y (by
    have c := (negative (x:=y)).symm.trans negSign;omega)
  simp only [select,lt,a,b]
  split <;> omega

abbrev single (x y : Pair) := !x.negative || y.negative || y.zero

theorem exactTest (lo : num x = bottom r) (hi : num y = top r) :
    single x y = true ↔ exactDeficit r := by
  rw [single,Bool.or_eq_true,Bool.or_eq_true,negative,nonnegative,isZero,lo,hi,exactDeficit]
  omega

def rangeTest (l h e c d : Pair) : Prop :=
  if !l.negative then d.zero = true ∧ c.same e = true
  else if h.negative || h.zero then c.zero = true ∧ d.same e.neg = true
  else d.same l.neg = true ∧ c.same (Pair.select (h.lt (e.add d)) h (e.add d)) = true

theorem boundChecked {l h e c d : Pair} (ok : Ranges r)
    (lo : num l = bottom r) (hi : num h = top r) (eq : num e = equity r)
    (claim : val c = claims r) (loss : val d = deficit r)
    (small : claims r ≤ cap*scale) (low : deficit r ≤ cap*scale) :
    rangeTest l h e c d ↔ ReceiptFinalHistorical.bounds r := by
  obtain ⟨lb,hb,eb,le,ge⟩ := ok
  unfold cap scale at small low
  unfold limit at lb hb eb
  have ca := ReceiptFinalMath.nat c (by omega)
  have da := ReceiptFinalMath.nat d (by omega)
  have mid : num h < 0 ∨ num h = 0 ↔ top r ≤ 0 := by omega
  simp only [rangeTest,nonnegative,Bool.or_eq_true,negative,isZero,mid,lo,
    ReceiptFinalHistorical.bounds]
  split
  · rw [ReceiptFinalMath.eq,eq,ca,da,loss,claim];omega
  split
  · rw [ReceiptFinalMath.eq,negated (by omega),eq,da,ca,loss,claim];omega
  · rw [ReceiptFinalMath.eq,negated (by omega),lo,da,loss]
    apply and_congr_right
    intro dEq
    have sum := adds (x:=e) (y:=d) (by omega)
    have pos : 0 ≤ num h := by omega
    have ok : 0 ≤ num (e.add d) := by omega
    rw [same,← Int.ofNat_inj,minimum pos ok,sum,eq,da,loss,hi,claim]

theorem reserveChecked {l h d k : Pair} {n : Ptr}
    (lo : num l = bottom r) (hi : num h = top r) (loss : val d = deficit r)
    (kept : val k = earmarked r) (drawn : n.toNat = draw r)
    (fits : deficit r ≤ draw r*scale) :
    k.same (Pair.select (single l h) ((Pair.units n).sub d) (Pair.units n)) = true ↔
      reserve r := by
  simp only [same,select,exactTest lo hi,kept,reserve]
  split
  · rw [subNat (by rw [units,loss,drawn];exact fits),units,drawn,loss]
    unfold scale at *
    omega
  · rw [units,drawn]
    unfold scale
    omega

end Program.ReceiptFinalLimits
