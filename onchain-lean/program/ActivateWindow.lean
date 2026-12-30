import ActivateBounds

namespace Program.ActivateWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveTime

def check (a clock : Ptr) : SolanaM Unit := do
  let slot ← loadU64 clock 0
  let now ← loadU64 clock 32
  let pubSlot ← loadU64 a 119
  let pubTime ← loadU64 a 127
  SolanaM.require (pubSlot <= slot && slot-pubSlot <= 4000 &&
    now < 0x8000000000000000 && pubTime <= now && now-pubTime <= 600) 6018
  let next ← loadU64 a 205
  SolanaM.require (now < next && next < 0x8000000000000000) 6019
  SolanaM.require ((← loadU64 a 214) > 0) 6020

def Live (c : RiskWire.Clock) (a : Raw) : Prop :=
  RiskWire.live c (Wire.read a.data 119 8) (RiskWire.signed a.data 127 8)
    (RiskWire.signed a.data 205 8) ∧ 0 < word a 214

variable {s : SvmState} {p clock : Ptr} {a : Raw} {c : RiskWire.Clock}

theorem current (im : BytesAt s p a.data) (sz : a.data.length = 243)
    (h : Values s clock c) (t : SvmState) :
    check p clock s = .ok () t ↔ Live c a ∧ t = s := by
  have slot : (s.readU64 (p+119)).toNat = Wire.read a.data 119 8 := read64 im 119 (by omega)
  have pub : (s.readU64 (p+127)).toBitVec.toInt = RiskWire.signed a.data 127 8 :=
    OwnerDelegate.signedRead (read64 im 127 (by omega))
  have next : (s.readU64 (p+205)).toBitVec.toInt = RiskWire.signed a.data 205 8 :=
    OwnerDelegate.signedRead (read64 im 205 (by omega))
  have seq : s.readU64 (p+214) = word a 214 := OwnerRead.wordAt im 214 (by omega)
  have ok := ActivateBounds.live (s.readU64 clock) (s.readU64 (clock+32))
    (s.readU64 (p+119)) (s.readU64 (p+127)) (s.readU64 (p+205))
  rw [h.slot,h.now,slot,pub,next,← RiskWire.live_iff] at ok
  simp only [check,bind_ok_iff,OwnerContext.one,loadU64,rawLoadU64,UInt64.add_zero,
    require_ok_iff,SvmStep.ok.injEq,Live,← ok,← seq]
  grind

def profile (a rev : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 a 213) == 0) 6020
  let kind ← loadU8 a 10
  SolanaM.require ((kind == 1 || kind == 2) && (← loadU64 a 230) > 0 && (← loadU64 a 169) == rev) 6018

def Ready (a : Raw) (rev : UInt64) :=
  byte a 213 = 0 ∧ (byte a 10 = 1 ∨ byte a 10 = 2) ∧ 0 < word a 230 ∧ word a 169 = rev

theorem ready (im : BytesAt s p a.data) (sz : a.data.length = 243) (rev : UInt64) (t : SvmState) :
    profile p rev s = .ok () t ↔ Ready a rev ∧ t = s := by
  have status : s.mem (p+213) = byte a 213 := AccountImage.asByte im 213 (by omega)
  have kind : s.mem (p+10) = byte a 10 := AccountImage.asByte im 10 (by omega)
  have seq : s.readU64 (p+230) = word a 230 := OwnerRead.wordAt im 230 (by omega)
  have revision : s.readU64 (p+169) = word a 169 := OwnerRead.wordAt im 169 (by omega)
  simp [profile,bind_ok_iff,require_ok_iff,status,kind,seq,revision,Ready,and_assoc]

theorem ordinary (a : Raw) (rev : UInt64) (c : RiskWire.Clock) :
    Activation.ordinary c a rev = true ↔ Ready a rev ∧ Live c a ∧ ActivateBounds.Valid a := by
  simp only [Activation.ordinary,Ready,Live,ActivateBounds.Valid,Bool.and_eq_true,Bool.or_eq_true,
    beq_iff_eq,decide_eq_true_eq]
  grind

end Program.ActivateWindow
