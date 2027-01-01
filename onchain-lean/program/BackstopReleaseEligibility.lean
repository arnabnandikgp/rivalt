import BackstopReleaseAuthority
import CancelKeeperChecked

namespace Program.BackstopReleaseEligibility
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}

open WideMemory (value)
open CollectSequence (bind)
variable {m c a now q : Ptr} {ca ip : Raw}

theorem mature (exit now : Ptr) :
    ((exit != 0 && exit < 0x8000000000000000 && now >= exit) = true ∧
        now < 0x8000000000000000) ↔ 0 < exit.toBitVec.toInt ∧ exit.toBitVec.toInt ≤ now.toBitVec.toInt := by
  have := exit.toNat_lt
  have := now.toNat_lt
  simp only [Bool.and_eq_true,bne_iff_ne,ne_eq,decide_eq_true_eq,BitVec.toInt_eq_toNat_cond,
    UInt64.toNat_toBitVec,ge_iff_le,UInt64.le_iff_toNat_le,UInt64.lt_iff_toNat_lt,
    show (0x8000000000000000 : Ptr).toNat = 2^63 by rfl,←UInt64.toNat_inj,UInt64.toNat_zero]
  omega

def clear (c a now q : Ptr) : SolanaM Unit := do
  let lots ← loadU64 c 86
  let held ← loadU64 a 137
  SolanaM.require (lots <= 100000000 && held <= 1000000000000000) 6010
  SolanaM.require (now < 0x8000000000000000 && q == 0 && (← Wide.zero (a+97)) &&
    (← Wide.zero (a+113)) && lots == 0 && held == 0 &&
    ((← loadU64 a 149) == 0 || (← loadU32 a 145) == 0)) 6012

theorem last :
    clear c a now q s = .ok () t ↔
      now < 0x8000000000000000 ∧ q = 0 ∧ value s (a+97) = 0 ∧ value s (a+113) = 0 ∧
      s.readU64 (c+86) = 0 ∧ s.readU64 (a+137) = 0 ∧
      (s.readU64 (a+149) = 0 ∨ s.readU32 (a+145) = 0) ∧ t = s := by
  simp [clear,bind_ok_iff,require_ok_iff,WideOperation.zero,and_assoc]
  grind

theorem zeroCoefficient (h : value s p = 0) :
    CancelKeeperRow.coefficient p s = .ok () s := by
  rw [value,WideValue.join] at h
  have h : s.readU64 p = 0 ∧ s.readU64 (p+8) = 0 := by
    rw [←UInt64.toNat_inj,←UInt64.toNat_inj (a:=s.readU64 (p+8)),UInt64.toNat_zero]
    omega
  simp only [CancelKeeperRow.coefficient,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,
    UInt64.add_zero,h.1,h.2]
  rfl

theorem zeroPosition :
    CancelKeeperRow.position (a+53) 0 false s = .ok () t ∧
      value t (a+97) = 0 ∧ value t (a+113) = 0 ↔
    t = s ∧ value s (a+65) = 0 ∧ value s (a+81) = 0 ∧
      value s (a+97) = 0 ∧ value s (a+113) = 0 := by
  rw [CancelKeeperPosition.split,CancelKeeperPosition.last,ite_eq_left (by decide)]
  simp only [UInt64.add_assoc,show (53:Ptr)+12=65 by rfl,show (53:Ptr)+28=81 by rfl,
    show (53:Ptr)+44=97 by rfl,show (53:Ptr)+60=113 by rfl]
  constructor
  · simp [CancelKeeperRow.coefficient,bind_ok_iff,WideOperation.zero,require_ok_iff]
    grind
  · rintro ⟨eq,x,y,t0,f0⟩
    subst t
    refine ⟨?_,t0,f0⟩
    have ok : SolanaM.require (decide ((0:Ptr) <= 100000000)) 6010 s = .ok () s := rfl
    rw [bind ok,bind (zeroCoefficient t0),bind (zeroCoefficient f0),bind (WideOperation.zero ..),
      bind (WideOperation.zero ..),x,y]
    rfl

theorem decision :
    BackstopRelease.eligible c a now s = .ok () t ↔
      0 < (s.readU64 (c+110)).toBitVec.toInt ∧
      (s.readU64 (c+110)).toBitVec.toInt ≤ now.toBitVec.toInt ∧ s.readU64 (a+57) = 0 ∧
      value s (a+65) = 0 ∧ value s (a+81) = 0 ∧ value s (a+97) = 0 ∧
      value s (a+113) = 0 ∧ s.readU64 (c+86) = 0 ∧ s.readU64 (a+137) = 0 ∧
      (s.readU64 (a+149) = 0 ∨ s.readU32 (a+145) = 0) ∧ t = s := by
  let exit := s.readU64 (c+110)
  have eq : BackstopRelease.eligible c a now s =
      (do
        SolanaM.require (exit != 0 && exit < 0x8000000000000000 && now >= exit) 6038
        let q ← loadU64 a 57
        CancelKeeperRow.position (a+53) (PlacementPortfolio.size q) (q >= 0x8000000000000000)
        clear c a now q : SolanaM Unit) s := rfl
  rw [eq]
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,loadU64_ok_iff,last]
  constructor
  · rintro ⟨_,⟨time,rfl⟩,_,_,⟨rfl,rfl⟩,u,valid,hi,z,t0,f0,more⟩
    rw [z] at valid
    obtain ⟨rfl,x,y,_⟩ := zeroPosition.mp ⟨valid,t0,f0⟩
    obtain ⟨pos,active⟩ := (mature exit now).mp ⟨time,hi⟩
    exact ⟨pos,active,z,x,y,t0,f0,more⟩
  · rintro ⟨pos,active,z,x,y,t0,f0,more⟩
    obtain ⟨step,hi⟩ := (mature exit now).mpr ⟨pos,active⟩
    refine ⟨_,⟨step,rfl⟩,_,_,⟨rfl,rfl⟩,s,?_,hi,z,t0,f0,more⟩
    rw [z]
    exact (zeroPosition.mpr ⟨rfl,x,y,t0,f0⟩).1

theorem selected (cap : BytesAt s c ca.data) (hc : 127 ≤ ca.data.length)
    (pos : BytesAt s a ip.data) (ha : 157 ≤ ip.data.length) :
    BackstopRelease.eligible c a now s = .ok () t ↔
      eligible now.toBitVec.toInt ca ip ∧ t = s := by
  have qty (off : Nat) (b : off+8 ≤ ip.data.length) :
      s.readU64 (a+UInt64.ofNat off) = 0 ↔ read ip.data off 8 = 0 := by
    rw [←UInt64.toNat_inj,read64 pos off b,UInt64.toNat_zero]
  have lots : s.readU64 (c+86) = 0 ↔ read ca.data 86 8 = 0 := by
    rw [←UInt64.toNat_inj,←read64 cap 86 (by omega)];rfl
  have orders : s.readU32 (a+145) = 0 ↔ read ip.data 145 4 = 0 := by
    rw [←UInt32.toNat_inj,←read32 pos 145 (by omega)];rfl
  rw [decision,eligible,maturity,←OwnerRead.wordAt cap 110 (by omega),
    ←WideMemory.read pos 65 (by omega),←WideMemory.read pos 81 (by omega),
    ←WideMemory.read pos 97 (by omega),←WideMemory.read pos 113 (by omega),
    ←qty 57 (by omega),←qty 137 (by omega),←qty 149 (by omega),lots,orders]
  simp only [and_assoc]
  rfl

end Program.BackstopReleaseEligibility
