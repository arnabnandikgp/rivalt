import PlacementDraftRead

namespace Program.PlacementPositionResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectLeg (leg)
open CollectSequence (bind refused)
open GovernInput (Frame)
open Portfolio (validLeg)
variable {s : SvmState} {slot n : Ptr} {neg : Bool}

def Outcome (s : SvmState) (op : SvmStep Unit) :=
  ∃ t k b, k ≤ 48 ∧ Frame s t k ∧ op = SolanaM.require b 6012 t

theorem direct (s : SvmState) (b : Bool) : Outcome s (SolanaM.require b 6012 s) :=
  ⟨s,0,b,by decide,⟨rfl,fun _ _ => rfl,rfl⟩,rfl⟩

theorem earlier (s : SvmState) (b : Bool) (body : Unit → SolanaM Unit)
    (later : b = true → Outcome s (body () s)) :
    Outcome s ((SolanaM.require b 6012 >>= body) s) := by
  cases b
  · exact direct s false
  · exact later rfl

theorem last (sp : CollectMagnitudes.Space s slot) (q : n.toNat = (leg s slot).q.natAbs)
    (lim : n.toNat ≤ 100000000) (neg : Bool) :
    Outcome s (CollectPosition.tail slot n neg s) := by
  by_cases zero : n = 0
  · rw [CollectPosition.tail,ite_eq_left (beq_iff_eq.mpr zero),CollectPosition.zero,
      bind (WideOperation.zero s (slot+12)),bind (WideOperation.zero s (slot+28))]
    exact direct s _
  · have pos : 0 < n.toNat := Nat.pos_of_ne_zero (fun z => zero (UInt64.toNat_inj.mp z))
    let b := s.stackSp-48
    have level : b.toNat + 48 = s.stackSp.toNat := by
      have room := sp.room
      rw [show b = s.stackSp - 48 from rfl,UInt64.toNat_sub_of_le s.stackSp 48
        (UInt64.le_iff_toNat_le.mpr room),show (48 : Ptr).toNat = 48 by rfl]
      omega
    obtain ⟨u,op,_,frame⟩ := CollectMagnitudes.build sp level q lim
    have alloc : stackAlloc 48 s = .ok b {s with stackSp := b} := rfl
    rw [CollectPosition.tail,ite_eq_right (mt beq_iff_eq.mp zero),CollectPosition.nonzero,
      bind alloc,bind op,CollectBounds.reads _ _ _ _ _ pos lim]
    exact ⟨u,48,_,by decide,frame,rfl⟩

theorem wrap (s : SvmState) (p : Ptr) (body : Unit → SolanaM Unit)
    (later : Outcome s (body () s)) :
    Outcome s ((Collect.coefficient p >>= body) s) := by
  have eq (a b : SolanaM Unit) (same : a s = b s) : (a >>= body) s = (b >>= body) s := by
    simp only [Bind.bind,SolanaM.bind,same]
  rw [eq _ _ (CollectCoefficient.check _ _)]
  exact earlier s _ body (fun _ => later)

theorem all (sp : CollectMagnitudes.Space s slot) (q : n.toNat = (leg s slot).q.natAbs)
    (sign : neg = true ↔ (leg s slot).q < 0) :
    ∃ t k, k ≤ 48 ∧ Frame s t k ∧
      Collect.position slot n neg s = if validLeg (leg s slot) then .ok () t else .err 6012 t := by
  have result : Outcome s (Collect.position slot n neg s) := by
    rw [CollectPosition.split]
    apply earlier
    intro le
    apply wrap
    apply wrap
    exact last sp q (UInt64.le_iff_toNat_le.mp (of_decide_eq_true le)) neg
  obtain ⟨t,k,b,small,frame,step⟩ := result
  have ok := (CollectPosition.checked sp q sign).iff
  rw [step] at ok
  have same : b = validLeg (leg s slot) := by
    apply Bool.eq_iff_iff.mpr
    rw [← ok]
    cases b <;> simp [GovernProof.Success,SolanaM.require,SolanaM.pure,SolanaM.fail]
  rw [same] at step
  refine ⟨t,k,small,frame,?_⟩
  rw [step]
  cases validLeg (leg s slot) <;> rfl

end Program.PlacementPositionResult
