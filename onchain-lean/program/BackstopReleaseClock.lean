import BackstopReleaseEligibility
import BackstopExitEffect

namespace Program.BackstopReleaseClock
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
open BackstopReleaseRoute
open StartInput (Input)
open BankTable (descriptor)
open GovernInput (Frame)
variable {q : Slots} {i count used : Nat}

open BackstopReleaseHeader (Images)
open MakerClock (ptr start stamp)
open CollectSequence (bind)
open GovernInput (compose)
open GovernCheck (Spec)

theorem held (im : Images s q rt f) (head : header rt f) (space : 584 < s.stackSp.toNat)
    (aligned : s.stackSp.toNat % 8 = 0) (time : s.unixTimestamp.toBitVec.toInt = rt.now)
    (pre : Frame s t 544) :
    Spec t (BackstopRelease.clock (dataPtr q.c) (dataPtr q.p) t) 40
      (eligible rt.now f.capacity.raw f.position.raw) := by
  have low := im.base.low
  have level := pre.level
  have same : t.unixTimestamp = s.unixTimestamp := congrArg Prod.fst pre.trace
  have clk : StartGrant.Clock t rt.now := ⟨by omega,by omega,by omega,by rw [same];exact time⟩
  obtain ⟨call,frame,now⟩ := StartGrant.read clk
  have alloc : stackAlloc 40 t = .ok (ptr t) (start t) := rfl
  have check : Owner.check ((0:Ptr) == 0) (stamp t) = .ok () (stamp t) := rfl
  have load : loadU64 (ptr t) 32 (stamp t) = .ok ((stamp t).readU64 (ptr t+32)) (stamp t) := rfl
  rw [BackstopRelease.clock,bind alloc,bind call,bind check,bind load]
  have fr : Frame s (stamp t) 584 := compose pre frame
  have ca : BytesAt (stamp t) (dataPtr q.c) f.capacity.raw.data :=
    (MakerHeader.later im.base.capacity fr).bytes
  have ip : BytesAt (stamp t) (dataPtr q.p) f.position.raw.data := (MakerHeader.later im.pos fr).bytes
  have eq (v : SvmState) := BackstopReleaseEligibility.selected (t:=v)
    (now:=(stamp t).readU64 (ptr t+32)) ca head.1.2.2.2.1.2.1 ip head.2.2.1.2.1
  simp only [now] at eq
  constructor
  · simp only [GovernProof.Success,eq]
    exact ⟨fun ⟨_,ok,_⟩ => ok, fun ok => ⟨_,ok,rfl⟩⟩
  · intro v op
    rw [((eq v).mp op).2]
    exact frame

end Program.BackstopReleaseClock
