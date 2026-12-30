import Observe
import Venue.Observation

namespace Program.ObserveProof
open LeanSVM Venue Wire CashWire Owner

/-! Compare the exact oracle confidence test with the fixed-width
quotient and remainder computation for every allowed oracle price. -/
theorem limit (p : UInt64) (bps : UInt16) (cap : p.toNat ≤ 10^15) :
    (Observe.confidenceLimit p bps).toNat = p.toNat * bps.toNat / 10000 := by
  let q := p.toNat / 10000
  let r := p.toNat % 10000
  let b := bps.toNat
  have bmax : b ≤ 65535 := by have := bps.toNat_lt; omega
  have large : q*b ≤ 10^11*65535 := Nat.mul_le_mul (by unfold q; omega) bmax
  have small : r*b ≤ 9999*65535 := Nat.mul_le_mul (by unfold r; omega) bmax
  have split : p.toNat*b = q*b*10000 + r*b := by
    have e : p.toNat = q*10000 + r := by unfold q r; omega
    conv => lhs; rw [e,Nat.add_mul,Nat.mul_right_comm q]
  have cast : bps.toUInt64.toNat = b := by simp [b]
  have unit : (10000:UInt64).toNat = 10000 := rfl
  simp only [Observe.confidenceLimit,UInt64.toNat_add,UInt64.toNat_mul,UInt64.toNat_div,
    UInt64.toNat_mod,unit,cast]
  change ((q*b % 2^64) + (r*b % 2^64)/10000) % 2^64 = p.toNat*b/10000
  rw [Nat.mod_eq_of_lt (show q*b < 2^64 by omega),
    Nat.mod_eq_of_lt (show r*b < 2^64 by omega),
    Nat.mod_eq_of_lt (show q*b + r*b/10000 < 2^64 by omega),split]
  omega

theorem confidence (p low high : UInt64) (bps : UInt16) (cap : p.toNat ≤ 10^15) :
    (high == 0 && low <= Observe.confidenceLimit p bps) = true ↔
      (low.toNat + 2^64 * high.toNat) * 10000 ≤ p.toNat * bps.toNat := by
  have upper := (Observe.confidenceLimit p bps).toNat_lt
  rw [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    ← UInt64.toNat_inj,UInt64.toNat_zero,← Nat.le_div_iff_mul_le (by decide : 0 < 10000),
    ← limit p bps cap]
  omega

theorem boundary (s : SvmState) (now period : UInt64) (time : now.toNat < 2^63)
    (valid : period = 60 ∨ period = 3600) :
    let t := Observation.nextTime now.toNat period.toNat
    Observe.boundary now period s =
      if t < 2^63 then .ok (UInt64.ofNat t) s else .err 6010 s := by
  have checkPeriod : (period == 60 || period == 3600) = true := by
    rcases valid with rfl|rfl <;> decide
  have size : 0 < period.toNat ∧ period.toNat ≤ 3600 := by
    rcases valid with rfl|rfl <;> decide
  have rem := Nat.mod_lt now.toNat size.1
  let t := Observation.nextTime now.toNat period.toNat
  obtain ⟨later,upper,_⟩ := Observation.boundary now.toNat period.toNat size.1
  let next := now+(period-now%period)
  have value : next.toNat = t := by
    unfold next t Observation.nextTime
    rw [UInt64.toNat_add,UInt64.toNat_sub,UInt64.toNat_mod]
    omega
  have advance : now < next := UInt64.lt_iff_toNat_lt.mpr (value.symm ▸ later)
  have exactWord : UInt64.ofNat t = next := by rw [← value,UInt64.ofNat_toNat]
  have success : next < 0x8000000000000000 ↔ t < 2^63 := by
    rw [UInt64.lt_iff_toNat_lt,value]
    rfl
  change Observe.boundary now period s = if t < 2^63 then .ok (UInt64.ofNat t) s else .err 6010 s
  simp only [Observe.boundary,Owner.check,checkPeriod,Bind.bind,SolanaM.bind,SolanaM.require,
    ite_true,SolanaM.pure]
  by_cases ok : t < 2^63
  · have good := success.mpr ok
    simp only [show now + (period - now % period) = next by rfl, good, advance,
      decide_true,Bool.and_self,ite_true,ok,exactWord]
    rfl
  · have over := mt success.mp ok
    simp only [show now + (period - now % period) = next by rfl,over,decide_false,
      Bool.false_and,Bool.false_eq_true,ite_false,ok]
    rfl

theorem fundingOffsets (n : UInt32) (fits : n.toNat ≤ 32) :
    let off := (67:UInt64)+4*n.toUInt64
    off.toNat = 67+4*n.toNat ∧ off.toNat+88 ≤ 283 ∧
      (25+4*n.toUInt64).toNat = 25+4*n.toNat ∧ 42+(25+4*n.toUInt64).toNat = off.toNat := by
  have cast : n.toUInt64.toNat = n.toNat := by simp
  simp only [UInt64.toNat_add,UInt64.toNat_mul,cast,show (67:UInt64).toNat = 67 by rfl,
    show (4:UInt64).toNat = 4 by rfl,show (25:UInt64).toNat = 25 by rfl]
  omega

theorem publication (slot now published time previousSlot previousTime : UInt64) :
    (slot >= published && slot-published <= 4000 && now < 0x8000000000000000 &&
      now >= time && now-time <= 600 && published >= previousSlot &&
      (previousTime >= 0x8000000000000000 || time >= previousTime)) = true ↔
      published.toNat ≤ slot.toNat ∧ slot.toNat ≤ published.toNat + 4000 ∧
      0 ≤ time.toBitVec.toInt ∧ time.toBitVec.toInt ≤ now.toBitVec.toInt ∧ now.toBitVec.toInt ≤ time.toBitVec.toInt + 600 ∧
      previousSlot.toNat ≤ published.toNat ∧ previousTime.toBitVec.toInt ≤ time.toBitVec.toInt := by
  simp only [Bool.and_eq_true,Bool.or_eq_true,decide_eq_true_eq,ge_iff_le,
    UInt64.le_iff_toNat_le,UInt64.lt_iff_toNat_lt,UInt64.toNat_sub,
    show (4000:UInt64).toNat = 4000 by rfl,show (600:UInt64).toNat = 600 by rfl,
    show (0x8000000000000000:UInt64).toNat = 2^63 by rfl,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
  have s := slot.toNat_lt
  have p := published.toNat_lt
  have t := time.toNat_lt
  have a := now.toNat_lt
  have b := previousTime.toNat_lt
  omega

end Program.ObserveProof
