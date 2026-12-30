import FundSampleWire

namespace Program.FundSampleClock
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck FundSampleAdmission FundSampleRoute

/-! Allocate 40 bytes below the admission frames. The role lookup uses
136 more bytes below the clock. The sample then has 536 bytes available. -/
structure Runtime (s : SvmState) (e : Env) : Prop where
  room : 1176 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot
  time : s.unixTimestamp.toBitVec.toInt = e.clock.time
  positive : 0 ≤ e.clock.time

structure Read (s t : SvmState) (e : Env) : Prop where
  ok : getClock (ptr t) (start t) = .ok 0 (stamped t)
  frame : Frame s (stamped t) 504
  value : ObserveTime.Values (stamped t) (ptr t) e.clock
  level : (stamped t).stackSp = ptr t
  fit : (ptr t).toNat+40 ≤ 2^64

variable {s t v : SvmState} {p : Slots} {e : Env} {y : Rows}

theorem read (h : Runtime s e) (fr : Frame s t 464) : Read s t e := by
  have lev := fr.level
  have lim := s.stackSp.toNat_lt
  have room := h.room
  have bound := h.below
  have align := h.aligned
  have trace := fr.trace
  simp only [traceOf,Prod.mk.injEq] at trace
  have size : (ptr t).toNat+40 = t.stackSp.toNat := by
    rw [ptr,u64_sub_toNat_noWrap (by change 40 ≤ _;omega),show (40:Ptr).toNat = 40 by rfl];omega
  have place : ObserveTime.Place (ptr t) :=
    ⟨by rw [Ne,← UInt64.toNat_inj,UInt64.toNat_zero];omega,by omega,by omega,by omega⟩
  obtain ⟨ok,rd⟩ := ObserveTime.read (s := start t) (c := e.clock) place
    (by change t.slot.toNat = _;rw [trace.2.1,h.slot])
    (by change t.unixTimestamp.toBitVec.toInt = _;rw [trace.1,h.time])
  have level : (stamped t).stackSp = ptr t := rd.sp
  refine ⟨ok,⟨by rw [level];omega,?_,rd.quiet.trans fr.trace⟩,rd.data,level,place.fits⟩
  intro j hi
  exact (rd.keep j (by omega)).trans (fr.keep j hi)

def Answer (t : SvmState) (p : Slots) (e : Env) (y : Rows) :=
  Derives e y.b (GovernAccess.seeds y.d y.b) (GovernLookup.roleResult (stamped t) p.d p.b p.pid)

theorem signerSpec (h : Images s p e y) (run : Runtime s e) (rd : Read s t e)
    (ans : Answer t p e y) :
    Spec (stamped t) (signer p (ptr t) (stamped t)) 136
      (role e y.d y.b = true ∧ FundSampleHost.Reporter e.clock y.r y.m y.b) := by
  have fr := rd.frame
  have sp := fr.level
  have room := run.room
  exact FundReporter.checked ⟨(fr.keep p.r h.high).trans h.marker,
    by rw [SvmState.readU8,fr.keep _ h.flag];exact h.signed,
    keyAfter h.reporter fr,keyAfter h.d.info.address fr,after h.m fr,after h.b fr,keyAfter h.id fr,
    h.bs,h.ms,by omega,ans,rd.value,by rw [rd.level];exact Nat.le_refl _,rd.fit,run.positive⟩

theorem preserved (rd : Read s t e) (fr : Frame (stamped t) v 136) :
    Frame s v 640 ∧ ObserveTime.Values v (ptr t) e.clock ∧ v.stackSp.toNat ≤ (ptr t).toNat := by
  have lev := fr.level
  rw [rd.level] at lev
  refine ⟨compose rd.frame fr,rd.value.preserved rd.fit ?_,by omega⟩
  intro j hi _
  exact fr.keep j (by rw [rd.level];exact hi)

end Program.FundSampleClock
