import CancelKeeperPosition

namespace Program.CancelKeeperChecked
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectLeg (leg)
open CollectSequence (bind)
open GovernInput (Frame)
open Portfolio (validLeg)
open CollectMagnitudes (Space prepare)
open CollectBounds (step allowed)
variable {s t : SvmState} {slot n : Ptr} {neg : Bool}

open CancelKeeperPosition (arithmetic last endStep)

theorem before (s : SvmState) (b : Bool) (x y : Unit → SolanaM Unit)
    (later : b = true → x () s = arithmetic (y () s)) :
    (SolanaM.require b 6010 >>= x) s = arithmetic ((SolanaM.require b 6012 >>= y) s) := by
  cases b
  · rfl
  · exact later rfl

theorem earlier (s : SvmState) (p : Ptr) (x y : Unit → SolanaM Unit)
    (later : x () s = arithmetic (y () s)) :
    (CancelKeeperRow.coefficient p >>= x) s = arithmetic ((Collect.coefficient p >>= y) s) := by
  let b := Activate.inRange (s.readU64 p) (s.readU64 (p+8)) 0x85acef8100000000 0x4ee2d6d415b
  have one : CancelKeeperRow.coefficient p s = SolanaM.require b 6010 s := by
    simp only [CancelKeeperRow.coefficient,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
    rfl
  have two : Collect.coefficient p s = SolanaM.require b 6012 s := by
    simp only [Collect.coefficient,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
    rfl
  have eq (a c : SolanaM Unit) (k : Unit → SolanaM Unit) (same : a s = c s) :
      (a >>= k) s = (c >>= k) s := by simp only [Bind.bind,SolanaM.bind,same]
  rw [eq _ _ _ one,eq _ _ _ two]
  exact before _ _ _ _ fun _ => later

theorem relation (sp : Space s slot) (q : n.toNat = (leg s slot).q.natAbs) :
    CancelKeeperRow.position slot n neg s = arithmetic (Collect.position slot n neg s) := by
  rw [CancelKeeperPosition.split,CollectPosition.split]
  apply before
  intro le
  apply earlier
  apply earlier
  exact endStep sp q (UInt64.le_iff_toNat_le.mp (of_decide_eq_true le)) neg

theorem exactCode (sp : Space s slot) (q : n.toNat = (leg s slot).q.natAbs)
    (sign : neg = true ↔ (leg s slot).q < 0) :
    ∃ t k, k ≤ 48 ∧ Frame s t k ∧
      CancelKeeperRow.position slot n neg s = if validLeg (leg s slot) then .ok () t else .err 6010 t := by
  obtain ⟨u,k,b,frame,eq⟩ := PlacementPositionResult.all sp q sign
  refine ⟨u,k,b,frame,?_⟩
  rw [relation sp q,eq]
  split <;> rfl

theorem agrees (sp : Space s slot) (q : n.toNat = (leg s slot).q.natAbs) :
    CancelKeeperRow.position slot n neg s = .ok () t ↔ Collect.position slot n neg s = .ok () t := by
  rw [relation sp q]
  cases Collect.position slot n neg s <;> simp [arithmetic]

end Program.CancelKeeperChecked
