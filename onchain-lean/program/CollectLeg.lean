import CollectCoefficient
import CollectMultiple

namespace Program.CollectLeg
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory OwnerImage

/-! Read the position before classifying it. The unsigned magnitude
is defined even at the most negative signed quantity. -/
def leg (s : SvmState) (p : Ptr) : Risk.Leg :=
  ⟨(s.readU64 (p+4)).toBitVec.toInt,FundSigned.signed (value s (p+12)),
    FundSigned.signed (value s (p+44)),FundSigned.signed (value s (p+60)),
    FundSigned.signed (value s (p+28))⟩

theorem decoded {s : SvmState} {p : Ptr} {m : CashWire.Raw}
    (im : BytesAt s p m.data) (len : m.data.length = 1698) (i : Nat) (h : i < 16) :
    leg s (p+UInt64.ofNat (154+96*i)) = RiskWire.readLeg m i := by
  let off := 154 + 96*i
  have q := OwnerDelegate.signedRead (read64 im (off+4) (by unfold off;omega))
  have g (j : Nat) (sz : j ≤ 60) := FundSigned.decode im (off+j) (by unfold off;omega)
  have b := g 12 (by decide)
  have c := g 28 (by decide)
  have t := g 44 (by decide)
  have f := g 60 (by decide)
  rw [UInt64.ofNat_add,← UInt64.add_assoc] at q b c t f
  rw [RiskWire.readLeg,leg,← q,← b,← c,← t,← f]
  rfl

def short (q : UInt64) := decide (q ≥ 0x8000000000000000)
def size (q : UInt64) := if short q then 0-q else q

theorem quantity (q : UInt64) :
    (size q).toNat = q.toBitVec.toInt.natAbs ∧
    (short q = true ↔ q.toBitVec.toInt < 0) := by
  have := q.toNat_lt
  simp only [size,short,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,
    show (0x8000000000000000:UInt64).toNat = 2^63 by rfl,
    BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
  split <;> split
  all_goals try rw [UInt64.toNat_sub,UInt64.toNat_zero]
  all_goals omega

theorem divides (x y : Int) :
    x.natAbs % y.natAbs = 0 ↔ x % y = 0 := by
  rw [← Nat.dvd_iff_mod_eq_zero,← Int.dvd_iff_emod_eq_zero,Int.natAbs_dvd_natAbs]

def Aligned (l : Risk.Leg) :=
  (l.basis < 0 ↔ l.q < 0) ∧ l.q.natAbs * 1000000 ≤ l.basis.natAbs ∧
  l.basis.natAbs ≤ l.q.natAbs * 10^21 ∧ l.checkpoint.natAbs ≤ l.q.natAbs * 10^21 ∧
  l.basis.natAbs % 1000000 = 0 ∧ l.checkpoint.natAbs % l.q.natAbs = 0

def Good (l : Risk.Leg) :=
  l.q.natAbs ≤ 100000000 ∧ within l.trading coefficientLimit = true ∧
  within l.funding coefficientLimit = true ∧
  (if l.q = 0 then l.basis = 0 ∧ l.checkpoint = 0 else Aligned l)

theorem valid (l : Risk.Leg) : validLeg l = true ↔ Good l := by
  have div : l.basis.natAbs % 1000000 = 0 ↔ l.basis % quantum = 0 := divides l.basis quantum
  simp only [validLeg,Good,List.all_cons,List.all_nil,Bool.and_eq_true,and_true,
    beq_iff_eq,decide_eq_true_eq,within,coefficientLimit,Aligned,div,divides,
    Risk.side,priceLimit,quantum]
  by_cases flat : l.q = 0
  · simp [flat]
    omega
  · simp only [ite_eq_right flat,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq]
    split <;> simp only [Int.mul_neg,Int.mul_one,decide_eq_true_eq] <;> omega

theorem signedZero (s : SvmState) (p : Ptr) :
    FundSigned.signed (value s p) = 0 ↔ value s p = 0 := by
  have := WideMemory.size s p
  unfold FundSigned.signed
  split <;> omega

theorem flat (s : SvmState) (p : Ptr) (h : (leg s p).q = 0) (neg : Bool) :
    (∃ z, Collect.position p 0 neg s = .ok () z) ↔ validLeg (leg s p) = true := by
  rw [CollectCoefficient.flat,valid,Good,ite_eq_left h,h]
  simp only [Int.natAbs_zero,show 0 ≤ (100000000 : Nat) by decide,true_and,leg,
    signedZero,CollectCoefficient.ValidZero]

theorem flatSlot {s : SvmState} {p : Ptr} {m : CashWire.Raw}
    (im : BytesAt s p m.data) (len : m.data.length = 1698) (i : Nat) (h : i < 16)
    (zero : (RiskWire.readLeg m i).q = 0) :
    let slot := p+UInt64.ofNat (154+96*i)
    let q := s.readU64 (slot+4)
    (∃ z, Collect.position slot (size q) (short q) s = .ok () z) ↔
      validLeg (RiskWire.readLeg m i) = true := by
  intro slot q
  have dec := decoded im len i h
  rw [← dec] at zero ⊢
  have empty : size q = 0 := UInt64.toNat_inj.mp
    ((quantity q).1.trans (congrArg Int.natAbs zero))
  rw [empty,flat s slot zero]

end Program.CollectLeg
