import CohortCloseView
import AdlPermitLive

namespace Program.CohortCloseLive
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseRule (header permitted)
open CohortCloseWire (Slots)
open CohortCloseView (View)
open AccountView (dataPtr)
open AdlPermitLive (Clock stamp ptr start)
open GovernInput (Frame)
open CollectSequence (bind)
variable {s t : SvmState} {q : Slots} {b : CohortCloseRule.Bundle} {rt : StartRule.Runtime}
variable {slot now last x : Ptr} {msg : Bytes}

abbrev run (q : Slots) :=
  CohortCloseSource.live (dataPtr q.st) (dataPtr q.risk) (dataPtr q.c)

theorem notice (time : now.toBitVec.toInt = rt.now)
    (saved : last.toNat = Wire.read b.c.raw.data 110 8) :
    (now < 0x8000000000000000 && (last == 0 || Fund.signedLess now last)) = true ↔
      0 ≤ rt.now ∧ (Wire.read b.c.raw.data 110 8 = 0 ∨
        rt.now < RiskWire.signed b.c.raw.data 110 8) := by
  have pos : now < 0x8000000000000000 ↔ 0 ≤ rt.now := by
    rw [← time,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,UInt64.lt_iff_toNat_lt,
      show (0x8000000000000000:Ptr).toNat = 2^63 by rfl]
    have := now.toNat_lt
    split <;> omega
  rw [Bool.and_eq_true,decide_eq_true_eq,pos,Bool.or_eq_true,beq_iff_eq,
    ← UInt64.toNat_inj,saved,UInt64.toNat_zero,FundFresh.less,OwnerDelegate.signedRead saved,time]

variable (im : View s q msg b) (hd : header rt b) (clock : Clock s rt slot)
  (space : 40 < s.stackSp.toNat)
include im hd clock space

theorem checked : run q s = .ok x t ↔ permitted rt slot b ∧ x = slot ∧ t = stamp s := by
  obtain ⟨call,frame,values⟩ := AdlPermitLive.readClock clock space
  have atSlot : (stamp s).readU64 (ptr s) = slot := UInt64.toNat_inj.mp values.slot
  have time : ((stamp s).readU64 (ptr s+32)).toBitVec.toInt = rt.now := values.now
  have data := im.later frame
  have width := CohortCloseView.width hd
  have cl : 127 ≤ b.c.raw.data.length := hd.2.2.2.2.2.2.2.2.2.2.2.2.1
  have last : ((stamp s).readU64 (dataPtr q.c+110)).toNat = Wire.read b.c.raw.data 110 8 :=
    read64 data.capacity.bytes 110 (by omega)
  have check (u : SvmState) :
      TradeSnapshot.verify (dataPtr q.st) (dataPtr q.risk) slot
        ((stamp s).readU64 (ptr s+32)) (stamp s) = .ok () u ↔
      TradeDecision.outcome b.st.raw b.risk.raw slot.toNat rt.now = none ∧ u = stamp s := by
    rw [← time]
    exact AdlPermitPrefix.accepted data.data.st.bytes width.st data.data.risk.bytes width.risk
  rw [CohortCloseLive.run,CohortCloseSource.live,
    bind (show stackAlloc 40 s = .ok (ptr s) (start s) by rfl),bind call,
    bind (show Owner.check (0 == (0:Ptr)) (stamp s) = .ok () (stamp s) by rfl),
    bind (show loadU64 (ptr s) 0 (stamp s) = .ok slot (stamp s) by
      simp only [loadU64,rawLoadU64,UInt64.add_zero,atSlot]),
    bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,notice time last]
  constructor
  · rintro ⟨_,⟨⟨pos,active⟩,rfl⟩,rest⟩
    rw [bind_ok_iff,OwnerContext.one] at rest
    simp only [check,pure_ok_iff] at rest
    obtain ⟨_,⟨valid,rfl⟩,rfl,rfl⟩ := rest
    exact ⟨⟨pos,active,valid⟩,rfl,rfl⟩
  · rintro ⟨⟨pos,active,valid⟩,rfl,rfl⟩
    refine ⟨_,⟨⟨pos,active⟩,rfl⟩,?_⟩
    rw [bind ((check _).mpr ⟨valid,rfl⟩)]
    rfl

theorem complete : (∃ t, run q s = .ok slot t) ↔ permitted rt slot b := by
  simp only [checked im hd clock space,true_and,exists_and_left,exists_eq,and_true]

theorem accepted (op : run q s = .ok x t) :
    x = slot ∧ Frame s t 40 ∧ permitted rt slot b := by
  obtain ⟨yes,same,rfl⟩ := (checked im hd clock space).mp op
  exact ⟨same,(AdlPermitLive.readClock clock space).2.1,yes⟩

end Program.CohortCloseLive
