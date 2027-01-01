import CancelKeeperRow
import PlacementPositionResult

namespace Program.CancelKeeperPosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectLeg (leg)
open CollectSequence (bind)
open GovernInput (Frame)
open Portfolio (validLeg)
open CollectMagnitudes (Space prepare)
open CollectBounds (step allowed)
variable {s t : SvmState} {slot n : Ptr} {neg : Bool}

def check (b slot n : Ptr) (neg : Bool) : SolanaM Unit := do
  SolanaM.require ((← Wide.sign (slot+12)) == neg &&
    ((← loadU64 b 24) > 0 || (← loadU64 b 16) >= n * 1000000) &&
    !(← Wide.less b (b+16)) && !(← Wide.less b (b+32)) &&
    (← Collect.multiple (b+16) 1000000) && (← Collect.multiple (b+32) n)) 6010

theorem reads (s : SvmState) (b slot n : Ptr) (neg : Bool)
    (pos : 0 < n.toNat) (lim : n.toNat ≤ 100000000) :
    check b slot n neg s = SolanaM.require (allowed s b slot n neg) 6010 s := by
  have basis := CollectMultiple.read s (b+16) 1000000 (by decide) (by decide)
  have cp := CollectMultiple.read s (b+32) n pos lim
  have hi : loadU64 b 24 s = .ok (s.readU64 (b+24)) s := rfl
  have lo : loadU64 b 16 s = .ok (s.readU64 (b+16)) s := rfl
  rw [check,step (WideOperation.sign s (slot+12)),step hi,step lo,
    step (WideOperation.less s b (b+16)),step (WideOperation.less s b (b+32)),step basis,step cp]
  rfl

def last (slot n : Ptr) (neg : Bool) : SolanaM Unit := do
  if n == 0 then
    SolanaM.require ((← Wide.zero (slot+12)) && (← Wide.zero (slot+28))) 6010
  else
    let b ← stackAlloc 48
    prepare b slot n
    check b slot n neg

theorem split (slot n : Ptr) (neg : Bool) :
    CancelKeeperRow.position slot n neg = (do
      SolanaM.require (n <= 100000000) 6010
      CancelKeeperRow.coefficient (slot+44)
      CancelKeeperRow.coefficient (slot+60)
      last slot n neg : SolanaM Unit) := by
  simp only [CancelKeeperRow.position,last,prepare,check,GovernRole.assoc]

def arithmetic : SvmStep Unit → SvmStep Unit
  | .ok _ u => .ok () u
  | .err _ u => .err 6010 u

theorem same (b : Bool) (s : SvmState) :
    SolanaM.require b 6010 s = arithmetic (SolanaM.require b 6012 s) := by
  cases b <;> rfl

theorem endStep (sp : Space s slot) (q : n.toNat = (leg s slot).q.natAbs)
    (lim : n.toNat ≤ 100000000) (neg : Bool) :
    last slot n neg s = arithmetic (CollectPosition.tail slot n neg s) := by
  by_cases zero : n = 0
  · rw [CollectPosition.tail,last,ite_eq_left (beq_iff_eq.mpr zero),
      ite_eq_left (beq_iff_eq.mpr zero),CollectPosition.zero,
      bind (WideOperation.zero s (slot+12)),bind (WideOperation.zero s (slot+28)),
      bind (WideOperation.zero s (slot+12)),bind (WideOperation.zero s (slot+28))]
    exact same _ _
  · have pos : 0 < n.toNat := Nat.pos_of_ne_zero (fun z => zero (UInt64.toNat_inj.mp z))
    let b := s.stackSp-48
    have level : b.toNat + 48 = s.stackSp.toNat := by
      have room := sp.room
      rw [show b = s.stackSp - 48 from rfl,UInt64.toNat_sub_of_le s.stackSp 48
        (UInt64.le_iff_toNat_le.mpr room),show (48 : Ptr).toNat = 48 by rfl]
      omega
    obtain ⟨u,op,_,_⟩ := CollectMagnitudes.build sp level q lim
    have alloc : stackAlloc 48 s = .ok b {s with stackSp := b} := rfl
    rw [CollectPosition.tail,last,ite_eq_right (mt beq_iff_eq.mp zero),
      ite_eq_right (mt beq_iff_eq.mp zero),CollectPosition.nonzero,bind alloc,bind op,
      bind alloc,bind op,CollectBounds.reads _ _ _ _ _ pos lim,reads _ _ _ _ _ pos lim]
    exact same _ _

end Program.CancelKeeperPosition
