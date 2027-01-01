import ReceiptMaterialExposure
import ReceiptMaterialEventInput

namespace Program.ReceiptMaterialProgress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalFields (Field piece readFour)
open ReceiptFinalHistorical
open ReceiptFinalMath
open ReceiptFinalInterval (byQty)
open SweepFeesEligible (load readByte requireStep)
open CollectSequence (bind)
open LaneEndSigns (wordNat)
open WideDivide (pack)
variable {x y z : Pair}
open ReceiptMaterialExposure

open ReceiptMaterialPlan (progress)
open ReceiptMaterialEventInput (Args)

theorem splitValue (x : Pair) :
    val (ReceiptMaterialPlan.credit x) = (num x).toNat ∧
    val (ReceiptMaterialPlan.cancelled x) = (-num x).toNat := by
  simp only [ReceiptMaterialPlan.credit,ReceiptMaterialPlan.cancelled,ReceiptFinalFields.select]
  by_cases less : x.negative = true
  · have eq := ReceiptFinalMath.abs (x:=x)
    rw [Pair.abs,Pair.choose,ReceiptFinalFields.select,ite_eq_left less] at eq
    have := negative.mp less
    rw [ite_eq_left less,ite_eq_left less,small,UInt64.toNat_zero,eq]
    omega
  · have := (ReceiptFinalMath.nat x (by have := mt negSign.mpr less;omega))
    rw [ite_eq_right less,ite_eq_right less,small,UInt64.toNat_zero,this]
    omega

theorem negBytes (small : val x < 2^127) :
    val x.neg = pack (-(val x : Int)) := by
  have h : (num x).natAbs < 2^127 := by
    rw [ReceiptFinalMath.nat x small,Int.natAbs_natCast]
    exact small
  rw [← ReceiptFinalMath.nat x small,← negated h,toUInt]

theorem args (im : Data s q msg b) (w : Width b) (ok : valid b) (yes : active b.r b.g) :
    Args b (quantity s q) (weightPair s q) (balancePair s q) (marked s q) := by
  have hit := markedRead im w ok yes
  have size := magnitude ok yes
  obtain ⟨cr,db⟩ := splitValue (marked s q)
  rw [hit] at cr db
  exact ⟨by rw [←lotsSigned im w,toUInt], lotsRead im w, by rw [←costRead im w ok,toUInt],
    fundsRead im w,cr,db,by rw [←hit,←negated (by rw [hit];omega),toUInt],
    by rw [negBytes (by rw [cr];omega),cr],
    by rw [negBytes (by rw [db];omega),db]⟩

def next (s : SvmState) (q : Slots) (x : Pair) :=
  (piece s (dataPtr q.g) 46).sub x
def paidPair (s : SvmState) (q : Slots) (x : Pair) :=
  (piece s (dataPtr q.g) 62).add (ReceiptMaterialPlan.credit x)
def debtPair (s : SvmState) (q : Slots) (x : Pair) :=
  (piece s (dataPtr q.g) 78).add (ReceiptMaterialPlan.cancelled x)

structure Updated (s : SvmState) (q : Slots) (b : Bundle) (x : Pair) : Prop where
  count : (s.readU32 (dataPtr q.g + 42)).toNat = remaining b.g
  net : num (next s q x) = after b
  paid : val (paidPair s q x) = ReceiptFinalHistorical.paid b.g + credit b
  debt : val (debtPair s q x) = ReceiptFinalHistorical.debt b.g + cancelled b

theorem sizes (im : Data s q msg b) (w : Width b) (yes : active b.r b.g) :
    paid b.g ≤ 10^27 ∧ debt b.g ≤ 10^27 ∧ (net b.g).natAbs ≤ 10^38 + 10^32 := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have a : paid b.g ≤ 10^27 := Nat.le_trans yes.2.1 yes.1.2.2.2.1.2.2.1
  have c : debt b.g ≤ 10^27 := Nat.le_trans yes.2.2.1 yes.1.2.2.2.1.2.2.2.1
  have eq := yes.2.2.2.2.2.2
  have e := (ReceiptFinalResume.ranges h yes.1).equity
  unfold ReceiptFinalLimits.limit at e
  exact ⟨a,c,by omega⟩

theorem carried (im : Data t q msg b) (w : Width b) (ok : valid b) (yes : active b.r b.g)
    (hit : num x = value b) (h : Field s (dataPtr q.g) b.g 103) : Updated s q b x := by
  have left : num (piece s (dataPtr q.g) 46) = net b.g := h.signedVal 46
  have paid : val (piece s (dataPtr q.g) 62) = ReceiptFinalHistorical.paid b.g := h.value 62
  have debt : val (piece s (dataPtr q.g) 78) = ReceiptFinalHistorical.debt b.g := h.value 78
  have size := magnitude ok yes
  obtain ⟨a,d,e⟩ := sizes im w yes
  obtain ⟨cr,db⟩ := splitValue x
  rw [hit] at cr db
  refine ⟨h.four 42,?_,?_,?_⟩
  · rw [next,subtracts (by rw [left,hit];omega),left,hit]
  · rw [paidPair,addNat (by rw [paid,cr];omega),paid,cr]
  · rw [debtPair,addNat (by rw [debt,db];omega),debt,db]

theorem totals (im : Data s q msg b) (w : Width b) (ok : valid b) (yes : active b.r b.g)
    (hit : num x = value b) : Updated s q b x :=
  carried im w ok yes hit ⟨im.g.bytes,w.g⟩

theorem checked (im : Data s q msg b) (w : Width b) (ok : valid b) (yes : active b.r b.g) :
    progress (dataPtr q.r) (dataPtr q.g) (marked s q) s = .ok () t ↔
      progressOK b ∧ t = s := by
  have up := totals im w ok yes (markedRead im w ok yes)
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have c : val (piece s (dataPtr q.r) 306) = claims b.r := h.value 306
  have d : val (piece s (dataPtr q.r) 354) = deficit b.r := h.value 354
  obtain ⟨cnt,net,paid,debt⟩ := up
  unfold next at net
  unfold paidPair at paid
  unfold debtPair at debt
  simp only [ReceiptMaterialPlan.progress,progressOK,readFour,ReceiptFinalFields.read,require_ok_iff,
    Bool.and_eq_true,Bool.or_eq_true,bne_iff_ne,ne_eq,←UInt32.toNat_inj,
    UInt32.toNat_zero,UInt32.toNat_one,cnt,notLess,c,d,paid,debt,isZero,net,and_assoc]

end Program.ReceiptMaterialProgress
