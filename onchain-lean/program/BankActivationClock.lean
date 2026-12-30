import BankActivation

namespace Program.BankActivationClock
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire Governance OwnerImage
variable {s t : SvmState} {p clock rev code : Ptr} {a st : Raw} {c : RiskWire.Clock}

def response (s : SvmState) (err : Option Ptr) : SvmStep Unit :=
  match err with
  | none => .ok () s
  | some code => .err code s

def profile (a : Raw) (rev : UInt64) : Option Ptr :=
  if byte a 213 = 0 then
    if (byte a 10 = 1 ∨ byte a 10 = 2) ∧ 0 < word a 230 ∧ word a 169 = rev then none else some 6018
  else some 6020

def window (c : RiskWire.Clock) (a : Raw) : Option Ptr :=
  if Observation.recent c (read a.data 119 8) (RiskWire.signed a.data 127 8) then
    if c.time < RiskWire.signed a.data 205 8 then
      if 0 < word a 214 then none else some 6020
    else some 6019
  else some 6018

theorem profileStep (im : BytesAt s p a.data) (size : a.data.length = 243) (r : UInt64) :
    ActivateWindow.profile p r s = response s (profile a r) := by
  have status : s.mem (p+213) = byte a 213 := AccountImage.asByte im 213 (by omega)
  have kind : s.mem (p+10) = byte a 10 := AccountImage.asByte im 10 (by omega)
  have seq : s.readU64 (p+230) = word a 230 := OwnerRead.wordAt im 230 (by omega)
  have revision : s.readU64 (p+169) = word a 169 := OwnerRead.wordAt im 169 (by omega)
  simp only [ActivateWindow.profile,Bind.bind,SolanaM.bind,SolanaM.require,loadU8,rawLoadU8,
    loadU64,rawLoadU64,SvmState.readU8,status,beq_iff_eq,profile]
  by_cases good : byte a 213 = 0
  · simp only [good,ite_true,SolanaM.pure,kind,seq,revision,Bool.and_eq_true,
      Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq,gt_iff_lt,and_assoc]
    split <;> rfl
  · simp only [good,ite_false,SolanaM.fail];rfl

theorem published (slot now pub time : UInt64) :
    (pub <= slot && slot-pub <= 4000 && now < 0x8000000000000000 &&
      time <= now && now-time <= 600) = true ↔
    pub.toNat ≤ slot.toNat ∧ slot.toNat ≤ pub.toNat+4000 ∧
      0 ≤ time.toBitVec.toInt ∧ time.toBitVec.toInt ≤ now.toBitVec.toInt ∧
      now.toBitVec.toInt ≤ time.toBitVec.toInt+600 := by
  have a := slot.toNat_lt
  have b := now.toNat_lt
  have c := pub.toNat_lt
  have d := time.toNat_lt
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    UInt64.lt_iff_toNat_lt,UInt64.toNat_sub,show (4000:UInt64).toNat = 4000 by rfl,
    show (600:UInt64).toNat = 600 by rfl,show (0x8000000000000000:UInt64).toNat = 2^63 by rfl,
    BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
  omega

theorem windowStep (im : BytesAt s p a.data) (sz : a.data.length = 243)
    (h : ObserveTime.Values s clock c) :
    ActivateWindow.check p clock s = response s (window c a) := by
  have slot : (s.readU64 (p+119)).toNat = read a.data 119 8 := read64 im 119 (by omega)
  have pub : (s.readU64 (p+127)).toBitVec.toInt = RiskWire.signed a.data 127 8 :=
    OwnerDelegate.signedRead (read64 im 127 (by omega))
  have next : (s.readU64 (p+205)).toBitVec.toInt = RiskWire.signed a.data 205 8 :=
    OwnerDelegate.signedRead (read64 im 205 (by omega))
  have seq : s.readU64 (p+214) = word a 214 := OwnerRead.wordAt im 214 (by omega)
  have fresh := published (s.readU64 clock) (s.readU64 (clock+32)) (s.readU64 (p+119)) (s.readU64 (p+127))
  have both := ActivateBounds.live (s.readU64 clock) (s.readU64 (clock+32))
    (s.readU64 (p+119)) (s.readU64 (p+127)) (s.readU64 (p+205))
  rw [h.slot,h.now,slot,pub,← Observation.fresh_iff] at fresh
  rw [h.slot,h.now,slot,pub,next] at both
  simp only [ActivateWindow.check,Bind.bind,SolanaM.bind,SolanaM.require,loadU64,rawLoadU64,
    UInt64.add_zero,window]
  by_cases ok : Observation.recent c (read a.data 119 8) (RiskWire.signed a.data 127 8) = true
  · have live := fresh.mpr ok
    have time := (Observation.fresh_iff ..).mp ok
    have deadline : (s.readU64 (clock+32) < s.readU64 (p+205) &&
        s.readU64 (p+205) < 0x8000000000000000) = true ↔ c.time < RiskWire.signed a.data 205 8 := by
      rw [and_iff_right live] at both
      simpa only [time.1,time.2.1,time.2.2.1,time.2.2.2.1,time.2.2.2.2,true_and] using both
    simp only [ok,live,ite_true,SolanaM.pure,deadline]
    by_cases openTime : c.time < RiskWire.signed a.data 205 8
    · simp only [openTime,ite_true,SolanaM.pure,seq,decide_eq_true_eq,gt_iff_lt]
      split <;> rfl
    · simp only [openTime,ite_false,SolanaM.fail];rfl
  · rw [ite_eq_right (mt fresh.mp ok),ite_eq_right ok]
    rfl

end Program.BankActivationClock
