import PlacementOrderAccount

namespace Program.PlacementBankClock
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open MakerClock (ptr start stamp)
open PlacementBankInput (slots rows)
open PlacementRoute (headers commit)
variable {s t u : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {b : Bool}

structure Runtime (s : SvmState) (e : Governance.Env) : Prop where
  room : 792 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  time : s.unixTimestamp.toBitVec.toInt = e.clock.time

structure Read (s t : SvmState) (e : Governance.Env) : Prop where
  ok : getClock (ptr t) (start t) = .ok 0 (stamp t)
  frame : Frame s (stamp t) 792
  value : ObserveTime.Values (stamp t) (ptr t) e.clock
  level : (stamp t).stackSp = ptr t
  fit : (ptr t).toNat+40 ≤ 2^64

theorem read (h : Runtime s e) (bound : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (fr : Frame s t 752) : Read s t e := by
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
  refine ⟨ok,⟨by rw [level];omega,?_,rd.quiet.trans fr.trace⟩,rd.data,level,place.fits⟩
  intro j hi
  exact (rd.keep j (by omega)).trans (fr.keep j hi)

def output (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  PlacementAddresses.destination (accPtr p xs 9) (OwnerPair.program p xs len) packed

theorem order (h : PlacementBankInput.Input s p xs len e) (fr : Frame s t 752) :
    output p len xs b t = .ok () u ↔
      PlacementOrderAccount.Valid (rows s p xs).order e.runtime.clearing b ∧ u = t := by
  have data := (PlacementBankInput.images h).program
  have wire : BankObserved.Input s p xs len := ⟨h.wire,h.low,by have := h.room;omega⟩
  have view := LaneEndWitnessHeader.account wire fr (i:=9) (by have := h.many;omega)
    (h.original 9 (by decide))
  exact PlacementOrderAccount.checked view (keyAfter data fr)

end Program.PlacementBankClock
