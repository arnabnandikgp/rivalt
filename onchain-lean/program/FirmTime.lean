import FirmPrice
import FirmBank

namespace Program.FirmTime
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open MakerClock (ptr start stamp)
open FirmRun (Inputs)

structure Clock (s : SvmState) (e : Env) : Prop where
  room : 40 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slotEq : s.slot = e.slot
  timeEq : s.unixTimestamp.toBitVec.toInt = e.time.toBitVec.toInt

theorem clockFrame (e : Env) (h : Clock s e) :
    getClock (ptr s) (start s) = .ok 0 (stamp s) ∧ Frame s (stamp s) 40 ∧
    ObserveTime.Values (stamp s) (ptr s) ⟨e.slot.toNat,e.time.toBitVec.toInt⟩ := by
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
  obtain ⟨call,result⟩ := ObserveTime.read (s := start s) (c := ⟨e.slot.toNat,e.time.toBitVec.toInt⟩)
    place (congrArg UInt64.toNat h.slotEq) h.timeEq
  have sp : (stamp s).stackSp = ptr s := result.sp
  have fr : Frame s (stamp s) 40 :=
    ⟨by rw [sp,level],fun j hi => result.keep _ (by omega),result.quiet⟩
  exact ⟨call,fr,result.data⟩


theorem reprice (h : Inputs s o b ix actor book msg true) (clock : Clock s e) :
    FirmChange.reprice o b ix s = FirmRun.result (stamp s) b e actor book msg true ∧
    Frame s (stamp s) 40 := by
  obtain ⟨call,fr,v⟩ := clockFrame e clock
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  have ok : Owner.check ((0:Ptr) == 0) (stamp s) = .ok () (stamp s) := rfl
  have later : Inputs (stamp s) o b ix actor book msg true := by
    have level := fr.level
    have le : (stamp s).stackSp.toNat ≤ s.stackSp.toNat := by omega
    exact ⟨keyAfter h.who fr,OwnerScratch.keepInput h.record h.above (below fr),Nat.le_trans le h.above,
      h.size,OwnerScratch.keepInput h.instruction h.high (below fr),Nat.le_trans le h.high,h.length⟩
  refine ⟨?_,fr⟩
  rw [FirmChange.reprice,MakerClock.bind alloc,MakerClock.bind call,MakerClock.bind ok]
  exact FirmPrice.price later v

def base (s : SvmState) (move : Bool) := if move then stamp s else s
def used (move : Bool) : Nat := if move then 40 else 0

theorem step (h : Inputs s o b ix actor book msg move) (clock : Clock s e) :
    FirmRoute.apply o b ix move s = FirmRun.result (base s move) b e actor book msg move ∧
      Frame s (base s move) (used move) := by
  cases move
  · exact ⟨FirmRun.revoke h e,⟨rfl,fun _ _ => rfl,rfl⟩⟩
  · exact reprice h clock

end Program.FirmTime
