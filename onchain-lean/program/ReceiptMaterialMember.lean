import ReceiptMaterialExposure

namespace Program.ReceiptMaterialMember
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

def low (s : SvmState) (q : Slots) :=
  byQty (ReceiptFinalEndpoint.bottom s (dataPtr q.r)) (quantity s q)
def high (s : SvmState) (q : Slots) :=
  byQty (ReceiptFinalBreach.ceilPair s (dataPtr q.r)) (quantity s q)

theorem bounds (im : Data s q msg b) (w : Width b) (ok : valid b) (yes : active b.r b.g) :
    num (low s q) = lots b * lower b.r ∧ num (high s q) = lots b * upper b.r := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have ep := yes.1.2.2.1.1
  have qval := lotsSigned im w
  have val1 := ReceiptFinalEndpoint.decoded h ep
  have val2 := ReceiptFinalBreach.ceilValue h ep
  have sz : (num (quantity s q)).natAbs ≤ 100000000 := by rw [qval];exact (limits ok).lots
  constructor
  · rw [low,ReceiptFinalQuantity.applied (by rw [val1];exact Nat.le_trans ep.2.2 (by decide)) sz,
      val1,qval]
  · rw [high,ReceiptFinalQuantity.applied (by rw [val2];exact ReceiptFinalBreach.upperRange ep) sz,
      val2,qval]

def gate (s : SvmState) (q : Slots) :=
  ReceiptMaterialPlan.member (dataPtr q.ip) (dataPtr q.r) (quantity s q) (weightPair s q)

theorem checked (im : Data s q msg b) (w : Width b) (ok : valid b) (yes : active b.r b.g) :
    gate s q s = .ok () t ↔ member b ∧ t = s := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have ep := yes.1.2.2.1.1
  have qval := lotsSigned im w
  have wval := costRead im w ok
  obtain ⟨lo,hi⟩ := bounds im w ok yes
  have a : (s.readU64 (dataPtr q.ip+137) = 0) ↔ atoms b.ip 137 = 0 := by
    have f : (s.readU64 (dataPtr q.ip+137)).toNat = atoms b.ip 137 :=
      read64 im.ip.bytes 137 (by have := w.ip;omega)
    rw [← UInt64.toNat_inj,f,UInt64.toNat_zero]
  have side : s.mem (dataPtr q.r+80) = byte b.r.raw 80 := h.one 80
  have off : s.mem (dataPtr q.r+89) = byte b.r.raw 89 := h.one 89
  have nz : (!(quantity s q).zero) = true ↔ lots b ≠ 0 := by
    rw [Bool.not_eq_true',← Bool.not_eq_true,isZero,qval]
  have same : ((quantity s q).negative == (s.mem (dataPtr q.r+80) == 1)) = true ↔
      (lots b < 0 ↔ byte b.r.raw 80 = 1) := by
    rw [beq_iff_eq,Bool.eq_iff_iff,negative,qval,beq_iff_eq,side]
  unfold low at lo
  unfold high ReceiptFinalBreach.ceilPair at hi
  simp only [gate,ReceiptMaterialPlan.member,load,readByte,requireStep,ReceiptFinalEndpoint.before h,
    and_iff_right ep,ReceiptFinalFields.read,require_ok_iff,member,Bool.and_eq_true,
    nz,same,off,negative,qval,decide_eq_true_eq,and_assoc]
  split <;> simp only [Bool.and_eq_true,less,notBelow,lo,hi,wval,beq_iff_eq,a,and_assoc]

/-- Expanding the signed interval comparison recovers the exact Euclidean
division used by the financial model for positive and negative positions. -/
theorem euclidean {n d t : Int} (pos : 0 < d) : n/d = t ↔ t*d ≤ n ∧ n < t*d+d := by
  rw [show t*d+d = (t+1)*d by rw [Int.add_mul,Int.one_mul],
    ← Int.le_ediv_iff_mul_le pos,← Int.ediv_lt_iff_lt_mul pos]
  omega

theorem tickMember {n a f j : Int} (nz : n ≠ 0) (pos : 0 < f) :
    (a*n.sign)/((n.natAbs : Int)*f) = j ↔
      (if n < 0 then n*(j*f+f) < a ∧ a ≤ n*(j*f) else n*(j*f) ≤ a ∧ a < n*(j*f+f)) := by
  by_cases neg : n < 0
  · rw [ite_eq_left neg,Int.sign_eq_neg_one_of_neg neg,Int.mul_neg_one,
      Int.ofNat_natAbs_of_nonpos (by omega),euclidean (Int.mul_pos (by omega) pos),Int.neg_mul,
      Int.mul_neg,Int.mul_add n,Int.mul_left_comm j n]
    omega
  · rw [ite_eq_right neg,Int.sign_eq_one_of_pos (by omega),Int.mul_one,
      Int.ofNat_natAbs_of_nonneg (by omega),euclidean (Int.mul_pos (by omega) pos),
      Int.mul_add n,Int.mul_left_comm j n]

theorem location (yes : active b.r b.g) (inCell : member b) :
    let k := (cost b * (lots b).sign) / ((lots b).natAbs * ReceiptFinalHistorical.width b.r : Int)
    k / 64 = page b.r ∧ k % 64 = (byte b.r.raw 89).toNat := by
  obtain ⟨nz,_,_,off,located⟩ := inCell
  have on := (tickMember (a:=cost b) (j:=tick b.r) nz yes.1.2.2.1.1.1).mpr located
  have n : (byte b.r.raw 89).toNat < 64 := UInt8.lt_iff_toNat_lt.mp off
  dsimp only
  rw [on,tick]
  omega

end Program.ReceiptMaterialMember
