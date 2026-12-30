import TickQuotient

namespace Program.TickPage
open LeanSVM LeanSVM.Verify Venue WideMemory WideDivide

/-! A 64-cell page is selected from the low 70 bits of a signed tick.
A range check on the high word prevents truncating a signed page. -/
def page (lo hi : Ptr) := (lo >>> 6) ||| (hi <<< 58)
def offset (lo : Ptr) := (lo &&& 63).toUInt8
def fits (hi : Ptr) := hi < 32 || hi >= 0xffffffffffffffe0

theorem words (lo hi : Ptr) :
    (page lo hi).toNat = WideValue.join lo hi / 64 % 2^64 ∧
    (offset lo).toNat = WideValue.join lo hi % 64 := by
  have small := lo.toNat_lt
  have bound : lo.toNat / 64 < 2^58 := by omega
  have right : (lo >>> 6).toNat = lo.toNat / 64 := by
    rw [UInt64.toNat_shiftRight,Nat.shiftRight_eq_div_pow];rfl
  have left : (hi <<< 58).toNat = 2^58*(hi.toNat%64) := by
    rw [UInt64.toNat_shiftLeft,Nat.shiftLeft_eq,Nat.mul_comm]
    change 2^58*hi.toNat%2^64 = _
    omega
  constructor
  · rw [page,UInt64.toNat_or,right,left,Nat.or_comm,← Nat.two_pow_add_eq_or_of_lt bound]
    unfold WideValue.join;omega
  · rw [offset,UInt64.toNat_toUInt8,UInt64.toNat_and,
      show (63:UInt64).toNat = 2^6-1 by rfl,Nat.and_two_pow_sub_one_eq_mod]
    unfold WideValue.join;omega

variable {lo hi : Ptr} {tick : Int}

theorem signed (matchTick : WideValue.join lo hi = pack tick) :
    (page lo hi).toNat = ((tick/64)%2^64).toNat ∧ (offset lo).toNat = (tick%64).toNat := by
  rw [(words lo hi).1,(words lo hi).2,matchTick]
  unfold pack
  omega

theorem range (matchTick : WideValue.join lo hi = pack tick)
    (bound : -(2^127) ≤ tick ∧ tick < 2^127) :
    fits hi = true ↔ -(2^63) ≤ tick / 64 ∧ tick / 64 < 2^63 := by
  rw [TickProof.representable]
  simp only [fits,Bool.or_eq_true,decide_eq_true_eq,ge_iff_le,UInt64.lt_iff_toNat_lt,
    UInt64.le_iff_toNat_le,show (32:Ptr).toNat = 32 by rfl,
    show (0xffffffffffffffe0:Ptr).toNat = 2^64-32 by rfl]
  have small := lo.toNat_lt
  unfold WideValue.join pack at matchTick
  omega

end Program.TickPage
