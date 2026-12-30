import StartPlan
import MakerInitClock
import FundFresh

namespace Program.StartGrant
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open StartRule (allowed)
open CollectSequence (bind)
open GovernInput (Frame keyAfter)
open MakerClock (ptr start stamp)
variable {s : SvmState} {x m now : Ptr} {k : Key} {ma : Raw} {time : Int}

theorem authorize (actor : Address.Stored s x k) (bytes : BytesAt s m ma.data)
    (wide : 150 ≤ ma.data.length) (clock : now.toBitVec.toInt = time) :
    OrderStart.authority x m now s =
      if allowed k ma time then .ok () s else .err 6001 s := by
  have owner : pubkeyEq x (m+42) s = .ok (k == key ma 42) s :=
    FundReportInput.same actor.bytes.data (AccountImage.asKey bytes 42 (by omega))
  have delegate : pubkeyEq x (m+109) s = .ok (k == key ma 109) s :=
    FundReportInput.same actor.bytes.data (AccountImage.asKey bytes 109 (by omega))
  have expiry : loadU64 m 141 s = .ok (word ma 141) s := by
    have eq : s.readU64 (m+141) = word ma 141 := OwnerRead.wordAt bytes 141 (by omega)
    rw [← eq];rfl
  have flags : loadU8 m 149 s = .ok (byte ma 149) s := by
    have eq : s.readU8 (m+149) = byte ma 149 := AccountImage.asByte bytes 149 wide
    rw [← eq];rfl
  rw [OrderStart.authority,bind owner,bind delegate,bind expiry,bind flags]
  simp only [SolanaM.require,Bool.or_eq_true,Bool.and_eq_true,beq_iff_eq,FundFresh.less,
    clock,allowed,and_assoc]
  split <;> rfl

structure Clock (s : SvmState) (time : Int) : Prop where
  room : 41 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  now : s.unixTimestamp.toBitVec.toInt = time

theorem read (h : Clock s time) :
    getClock (ptr s) (start s) = .ok 0 (stamp s) ∧ Frame s (stamp s) 40 ∧
    ((stamp s).readU64 (ptr s+32)).toBitVec.toInt = time := by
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
  obtain ⟨call,response⟩ := ObserveTime.read (s := start s)
    (c := ⟨s.slot.toNat,time⟩) place rfl h.now
  have sp : (stamp s).stackSp = ptr s := response.sp
  exact ⟨call,⟨by rw [sp,level],fun j hi => response.keep _ (by omega),response.quiet⟩,
    response.data.now⟩

theorem grant (h : Clock s time) (actor : Address.Stored s x k)
    (bytes : BytesAt s m ma.data) (high : s.stackSp.toNat ≤ m.toNat)
    (wide : 150 ≤ ma.data.length) :
    OrderStart.grant x m s =
      if allowed k ma time then .ok () (stamp s) else .err 6001 (stamp s) := by
  obtain ⟨call,frame,timeEq⟩ := read h
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have check : Owner.check ((0:Ptr) == 0) (stamp s) = .ok () (stamp s) := rfl
  have load : loadU64 (ptr s) 32 (stamp s) = .ok ((stamp s).readU64 (ptr s+32)) (stamp s) := rfl
  rw [OrderStart.grant,bind alloc,bind call,bind check,bind load]
  exact authorize (keyAfter actor frame)
    (OwnerScratch.keepInput bytes high (GovernInput.below frame)) wide timeEq

end Program.StartGrant
