import MakerManageWrite

namespace Program.MakerManageClock
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule

open MakerClock (ptr stamp start)
structure Ready (s : SvmState) (ix : Ptr) (e : MakerRule.Env) (msg : Bytes) : Prop where
  image : BytesAt s ix msg
  above : s.stackSp.toNat ≤ ix.toNat
  room : 704 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  slot : s.slot.toNat = e.slot.toNat
  width : 485 ≤ msg.length

theorem read (h : Ready s ix e msg) :
    getClock (ptr s) (start s) = .ok 0 (stamp s) ∧ Frame s (stamp s) 40 ∧
    ((stamp s).readU64 (ptr s)).toNat = e.slot.toNat := by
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
    (c := ⟨e.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩) place h.slot rfl
  have sp : (stamp s).stackSp = ptr s := result.sp
  have fr : Frame s (stamp s) 40 :=
    ⟨by rw [sp,level],fun j hi => result.keep _ (by omega),result.quiet⟩
  exact ⟨call,fr,result.data.slot⟩

theorem updater (h : Ready s ix e msg) :
    MakerCurve.updater (ix+445) (s.readU64 (ix+477)) s =
      (if MakerManageRule.updater e msg then .ok () (stamp s) else .err 6002 (stamp s)) ∧
    Frame s (stamp s) 40 := by
  obtain ⟨call,frame,slot⟩ := read h
  have moved := OwnerScratch.keepInput h.image h.above (GovernInput.below frame)
  have size := h.width
  have live := FundReportInput.nonzero moved 445 (by omega)
  have expiry := OwnerImage.read64 h.image 477 (by omega)
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have ok : Owner.check ((0:Ptr) == 0) (stamp s) = .ok () (stamp s) := rfl
  have now : loadU64 (ptr s) 0 (stamp s) = .ok ((stamp s).readU64 (ptr s)) (stamp s) := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero]
  refine ⟨?_,frame⟩
  change Create.nonzero (ix+445) _ = _ at live
  rw [MakerCurve.updater,MakerClock.bind alloc,MakerClock.bind call,MakerClock.bind ok,
    MakerClock.bind now,MakerClock.bind live]
  change (s.readU64 (ix+477)).toNat = _ at expiry
  rw [MakerInitClock.checkSlot _ _ (Wire.read msg 445 32) _ _ slot expiry]
  change SolanaM.require (MakerManageRule.updater e msg) 6002 _ = _
  cases MakerManageRule.updater e msg <;> rfl

end Program.MakerManageClock
