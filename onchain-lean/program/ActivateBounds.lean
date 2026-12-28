import ActivateProof
import ObserveFundedEntry

namespace Program.ActivateBounds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ActivateProof

/-! Connect the activation checks to the actual signed, two-word
fields of a risk snapshot, including the price scaling guard. -/

theorem signed {s : SvmState} {p : Ptr} {xs : Bytes} (im : BytesAt s p xs)
    (i : Nat) (fit : i+16 ≤ xs.length) :
    RiskWire.signed xs i 16 = pair (s.readU64 (p+UInt64.ofNat i)) (s.readU64 (p+UInt64.ofNat (i+8))) := by
  rw [RiskWire.signed,ObservePrice.wide im i fit,pair]
  have lo := (s.readU64 (p+UInt64.ofNat i)).toNat_lt
  have hi := (s.readU64 (p+UInt64.ofNat (i+8))).toNat_lt
  split <;> split <;> omega

theorem priceOK (lo hi : UInt64) :
    (Activate.inRange lo hi 0xc69b5a63f9a49c2c 0x8637bd05af6 = true ∧
      hi = 0 ∧ 0 < lo ∧ lo ≤ 1000000000000000) ↔ (0 < pair lo hi ∧ pair lo hi ≤ 10^15) := by
  have x := lo.toNat_lt
  have y := hi.toNat_lt
  rw [ActivateProof.price]
  simp only [pair,← UInt64.toNat_inj,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,
    UInt64.toNat_zero,show (1000000000000000:UInt64).toNat = 10^15 by rfl]
  omega

def check (a : Ptr) : SolanaM Unit := do
  let price ← loadU64 a 135
  let hi ← loadU64 a 143
  SolanaM.require (Activate.inRange price hi 0xc69b5a63f9a49c2c 0x8637bd05af6) 6010
  let initial ← loadU16 a 177
  let maintenance ← loadU16 a 179
  SolanaM.require (hi == 0 && price > 0 && price <= 1000000000000000 &&
    Activate.inRange (← loadU64 a 181) (← loadU64 a 189) 0x35c9adc5dea00000 0x36 &&
    maintenance < 10000 && maintenance <= initial && initial <= 10000) 6007

def Valid (a : Raw) :=
  let price := RiskWire.signed a.data 135 16
  0 < price ∧ price ≤ 10^15 ∧
    Portfolio.within (RiskWire.signed a.data 181 16) Portfolio.priceLimit = true ∧
    Wire.read a.data 179 2 < 10000 ∧ Wire.read a.data 179 2 ≤ Wire.read a.data 177 2 ∧
    Wire.read a.data 177 2 ≤ 10000

theorem checked {s : SvmState} {p : Ptr} {a : Raw} (im : BytesAt s p a.data)
    (size : a.data.length = 243) (t : SvmState) :
    check p s = .ok () t ↔ Valid a ∧ t = s := by
  have val : RiskWire.signed a.data 135 16 = pair (s.readU64 (p+135)) (s.readU64 (p+143)) :=
    signed im 135 (by omega)
  have idx : RiskWire.signed a.data 181 16 = pair (s.readU64 (p+181)) (s.readU64 (p+189)) :=
    signed im 181 (by omega)
  have init : (s.readU16 (p+177)).toNat = Wire.read a.data 177 2 := OwnerRead.read16 im 177 (by omega)
  have maint : (s.readU16 (p+179)).toNat = Wire.read a.data 179 2 := OwnerRead.read16 im 179 (by omega)
  have pr := priceOK (s.readU64 (p+135)) (s.readU64 (p+143))
  simp [check,bind_ok_iff,require_ok_iff,Valid,ActivateProof.index,val,idx,
    Portfolio.within,Portfolio.priceLimit,UInt16.lt_iff_toNat_lt,UInt16.le_iff_toNat_le,init,maint,
    show (10000:UInt16).toNat = 10000 by rfl,and_assoc]
  grind

theorem live (slot now pub time deadline : UInt64) :
    ((pub <= slot && slot-pub <= 4000 && now < 0x8000000000000000 &&
      time <= now && now-time <= 600) = true ∧
      (now < deadline && deadline < 0x8000000000000000) = true) ↔
    pub.toNat ≤ slot.toNat ∧ slot.toNat ≤ pub.toNat+4000 ∧
      0 ≤ time.toBitVec.toInt ∧ time.toBitVec.toInt ≤ now.toBitVec.toInt ∧
      now.toBitVec.toInt ≤ time.toBitVec.toInt+600 ∧ now.toBitVec.toInt < deadline.toBitVec.toInt := by
  have a := slot.toNat_lt
  have b := now.toNat_lt
  have c := pub.toNat_lt
  have d := time.toNat_lt
  have e := deadline.toNat_lt
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    UInt64.lt_iff_toNat_lt,UInt64.toNat_sub,show (4000:UInt64).toNat = 4000 by rfl,
    show (600:UInt64).toNat = 600 by rfl,show (0x8000000000000000:UInt64).toNat = 2^63 by rfl,
    BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
  omega

end Program.ActivateBounds
