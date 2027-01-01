import CancelClock
import PlacementBankClock

namespace Program.CancelClockService
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open MakerClock (ptr start stamp)
open CollectSequence (bind refused)
variable {s t u v w : SvmState} {p len height tail out : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool} {used : Nat}

def slot (u : SvmState) := (stamp u).readU64 (ptr u)
def now (u : SvmState) := (stamp u).readU64 (ptr u+32)

structure Read (s u : SvmState) (e : Governance.Env) (used : Nat) : Prop where
  ok : CancelClock.read u = .ok (ptr u) (stamp u)
  frame : Frame s (stamp u) (used+40)
  localFrame : Frame u (stamp u) 40
  value : ObserveTime.Values (stamp u) (ptr u) e.clock
  level : (stamp u).stackSp = ptr u
  fit : (ptr u).toNat+40 ≤ 2^64
  slotWord : loadU64 (ptr u) 0 (stamp u) = .ok (slot u) (stamp u)
  timeWord : loadU64 (ptr u) 32 (stamp u) = .ok (now u) (stamp u)

/-- The same service contract as placement. The lookup frame carries
the bank's slot and signed time through every reached address query. -/
theorem checked (h : PlacementBankClock.Runtime s e)
    (bound : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (fr : Frame s t used)
    (budget : used ≤ 584) (aligned : used % 8 = 0) : Read s t e used := by
  have lev := fr.level
  have lim := s.stackSp.toNat_lt
  have room := h.room
  have align := h.aligned
  have trace := fr.trace
  simp only [traceOf,Prod.mk.injEq] at trace
  have size : (ptr t).toNat+40 = t.stackSp.toNat := by
    rw [ptr,u64_sub_toNat_noWrap (by change 40 ≤ _;omega),show (40:Ptr).toNat = 40 by rfl];omega
  have place : ObserveTime.Place (ptr t) :=
    ⟨by rw [Ne,← UInt64.toNat_inj,UInt64.toNat_zero];omega,by omega,by omega,by omega⟩
  obtain ⟨ok,rd⟩ := ObserveTime.read (s:=start t) (c:=e.clock) place
    (by change t.slot.toNat = _;rw [trace.2.1,h.slot])
    (by change t.unixTimestamp.toBitVec.toInt = _;rw [trace.1,h.time])
  have level : (stamp t).stackSp = ptr t := rd.sp
  have afterClock : Frame t (stamp t) 40 := by
    refine ⟨by rw [level];omega,?_,rd.quiet⟩
    intro j hi
    exact rd.keep j (by omega)
  refine ⟨?_,compose fr afterClock,afterClock,rd.data,level,place.fits,?_,rfl⟩
  · have alloc : stackAlloc 40 t = .ok (ptr t) (start t) := rfl
    rw [CancelClock.read,bind alloc,bind ok]
    rfl
  · rw [loadU64_ok_iff,UInt64.add_zero];exact ⟨rfl,rfl⟩

end Program.CancelClockService
