import MakerShapeFull
import MakerClock
import MakerInitRule
import MakerInit
import FundReportInput

namespace Program.MakerInitClock
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open MakerClock (ptr stamp start)

structure Ready (s : SvmState) (ix : Ptr) (rt : MakerInitRule.Runtime) (msg : Bytes) : Prop where
  image : BytesAt s ix msg
  above : s.stackSp.toNat ≤ ix.toNat
  room : 704 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  slot : s.slot.toNat = rt.slot
  width : 577 ≤ msg.length

theorem read (h : Ready s ix rt msg) :
    getClock (ptr s) (start s) = .ok 0 (stamp s) ∧ Frame s (stamp s) 40 ∧
    ((stamp s).readU64 (ptr s)).toNat = rt.slot := by
  have room := h.room
  have level : (ptr s).toNat+40 = s.stackSp.toNat := by
    unfold ptr
    rw [u64_sub_toNat_noWrap (by change 40 ≤ _;omega),show (40:Ptr).toNat = 40 by rfl]
    omega
  have place : ObserveTime.Place (ptr s) := by
    have bound := h.below
    have fit := s.stackSp.toNat_lt
    have := h.aligned
    exact ⟨by intro z;rw [z] at level;change 0+40 = _ at level;omega,by omega,by omega,by omega⟩
  obtain ⟨call,result⟩ := ObserveTime.read (s := start s)
    (c := ⟨rt.slot,s.unixTimestamp.toBitVec.toInt⟩) place h.slot rfl
  have sp : (stamp s).stackSp = ptr s := result.sp
  have fr : Frame s (stamp s) 40 :=
    ⟨by rw [sp,level],fun j hi => result.keep _ (by omega),result.quiet⟩
  exact ⟨call,fr,result.data.slot⟩

def current (rt : MakerInitRule.Runtime) (msg : Bytes) : Bool :=
  if Wire.read msg 537 32 == 0 then Wire.read msg 569 8 == 0 else rt.slot < Wire.read msg 569 8

theorem checkSlot (slot expiry : Ptr) (key : Nat) (now untilExpiry : Nat)
    (time : slot.toNat = now) (valid : expiry.toNat = untilExpiry) :
    ((decide (key ≠ 0) && slot < expiry) || (!decide (key ≠ 0) && expiry == 0)) =
      (if key == 0 then untilExpiry == 0 else decide (now < untilExpiry)) := by
  subst now untilExpiry
  by_cases z : key = 0
  · apply Bool.eq_iff_iff.mpr
    simp [z,← UInt64.toNat_inj]
  · simp [z,UInt64.lt_iff_toNat_lt]

theorem updater (h : Ready s ix rt msg) :
    MakerCurve.updater (ix+537) (s.readU64 (ix+569)) s =
      (if current rt msg then .ok () (stamp s) else .err 6002 (stamp s)) ∧
    Frame s (stamp s) 40 := by
  obtain ⟨call,frame,slot⟩ := read h
  have moved := OwnerScratch.keepInput h.image h.above (GovernInput.below frame)
  have size := h.width
  have live := FundReportInput.nonzero moved 537 (by omega)
  have expiry := OwnerImage.read64 h.image 569 (by omega)
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have ok : Owner.check ((0:Ptr) == 0) (stamp s) = .ok () (stamp s) := rfl
  have now : loadU64 (ptr s) 0 (stamp s) = .ok ((stamp s).readU64 (ptr s)) (stamp s) := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero]
  refine ⟨?_,frame⟩
  change Create.nonzero (ix+537) _ = _ at live
  rw [MakerCurve.updater,MakerClock.bind alloc,MakerClock.bind call,MakerClock.bind ok,
    MakerClock.bind now,MakerClock.bind live]
  change (s.readU64 (ix+569)).toNat = _ at expiry
  rw [checkSlot _ _ (Wire.read msg 537 32) _ _ slot expiry]
  change SolanaM.require (current rt msg) 6002 _ = _
  cases current rt msg <;> rfl

end Program.MakerInitClock
