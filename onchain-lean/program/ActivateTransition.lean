import ActivateWrite

namespace Program.ActivateTransition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ActivateWrite

variable {s t : SvmState} {sp ap rev : Ptr} {st a : Raw} {c : RiskWire.Clock}

def Eligible (c : RiskWire.Clock) (st a : Raw) (rev : UInt64) :=
  (byte st 50 = 0 ∨ byte st 50 = 3) ∧ word st 42 = rev ∧ Activation.ordinary c a rev = true

theorem status (h : Context s sp ap st a c) (rev : Ptr) :
    ((s.readU8 (sp+50) == 0 || s.readU8 (sp+50) == 3) && s.readU64 (sp+42) == rev) = true ↔
    (byte st 50 = 0 ∨ byte st 50 = 3) ∧ word st 42 = rev := by
  have flag : s.readU8 (sp+50) = byte st 50 := AccountImage.asByte h.status 50 (by rw [h.size];decide)
  have val : s.readU64 (sp+42) = word st 42 := OwnerRead.wordAt h.status 42 (by rw [h.size];decide)
  simp only [flag,val,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq]

theorem eligible (h : Context s sp ap st a c)
    (ok : Activate.transition sp ap rev s = .ok () t) : Eligible c st a rev := by
  have step := ok
  simp only [Activate.transition,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU64,rawLoadU64,
    SolanaM.require] at step
  by_cases yes : ((s.readU8 (sp+50) == 0 || s.readU8 (sp+50) == 3) && s.readU64 (sp+42) == rev) = true
  · have pre := (status h rev).mp yes
    simp only [yes,ite_true,SolanaM.pure] at step
    cases op : Activate.ordinary ap rev s with
    | ok v u =>
      cases v
      exact ⟨pre.1,pre.2,((ActivateOrdinary.checked h.ordinary rev u).mp op).1⟩
    | err => rw [op] at step;contradiction
  · simp only [ite_eq_right yes,SolanaM.fail] at step;contradiction

def finish (s : SvmState) (sp ap rev seq : Ptr) :=
  (ActivateProof.started (ActivateOrdinary.result s) sp ap rev).writeU64 (ap+230) seq

theorem run (h : Context s sp ap st a c) (pre : Eligible c st a rev) :
    Activate.transition sp ap rev s = .ok () t ↔
    ∃ n seq, Transfer.next rev = some n ∧ Transfer.next (word a 230) = some seq ∧
      t = finish s sp ap rev seq := by
  have clock := (ActivateOrdinary.clock h.ordinary).2.2
  have im := OwnerScratch.keepInput h.status h.above (GovernInput.below clock)
  have risk := OwnerScratch.keepInput h.ordinary.snap h.ordinary.above (GovernInput.below clock)
  have stEq : (ActivateOrdinary.result s).readU64 (sp+42) = s.readU64 (sp+42) :=
    (OwnerRead.wordAt im 42 (by rw [h.size];decide)).trans
      (OwnerRead.wordAt h.status 42 (by rw [h.size];decide)).symm
  have seqEq : (ActivateOrdinary.result s).readU64 (ap+230) = s.readU64 (ap+230) :=
    (OwnerRead.wordAt risk 230 (by rw [h.ordinary.size];decide)).trans
      (OwnerRead.wordAt h.ordinary.snap 230 (by rw [h.ordinary.size];decide)).symm
  have ss := h.status.fits
  have sz := h.ordinary.snap.fits
  rw [h.size] at ss
  rw [h.ordinary.size] at sz
  have ready := (ActivateOrdinary.checked h.ordinary rev _).mpr ⟨pre.2.2,rfl⟩
  have current : s.readU64 (ap+230) = word a 230 :=
    OwnerRead.wordAt h.ordinary.snap 230 (by rw [h.ordinary.size];decide)
  rw [ActivateProof.transition s _ sp ap rev ss sz (.inl h.sep) ready stEq seqEq,
    ite_eq_left ((status h rev).mpr ⟨pre.1,pre.2.1⟩),current]
  cases Transfer.next rev <;> cases Transfer.next (word a 230) <;> simp [finish,eq_comm (a := t)]

theorem host (c : RiskWire.Clock) (st a x y : Raw) (rev : Ptr) :
    Activation.activate c st a rev = some (x,y) ↔ Eligible c st a rev ∧
      ∃ n seq, Transfer.next rev = some n ∧ Transfer.next (word a 230) = some seq ∧
        x = ActivateWrite.state st n ∧ y = ActivateWrite.risk a n seq := by
  simp only [Activation.activate_iff,Eligible,Transfer.next_iff,ActivateWrite.state,ActivateWrite.risk,and_assoc]

theorem complete (h : Context s sp ap st a c) {x y : Raw}
    (ok : Activation.activate c st a rev = some (x,y)) :
    ∃ post, Activate.transition sp ap rev s = .ok () post ∧ Effect s post sp ap x y := by
  obtain ⟨pre,n,seq,next,count,rfl,rfl⟩ := (host ..).mp ok
  have val : n = rev+1 := by
    simp only [Transfer.next] at next
    split at next <;> simp at next
    exact next.symm
  subst n
  exact ⟨_,(run h pre).mpr ⟨_,seq,next,count,rfl⟩,effect h rev seq⟩

theorem committed (h : Context s sp ap st a c) (ok : Activate.transition sp ap rev s = .ok () t) :
    ∃ x y, Activation.activate c st a rev = some (x,y) ∧ Effect s t sp ap x y := by
  have pre := eligible h ok
  obtain ⟨n,seq,next,count,_⟩ := (run h pre).mp ok
  have accepted := (host c st a _ _ rev).mpr ⟨pre,n,seq,next,count,rfl,rfl⟩
  obtain ⟨post,step,out⟩ := complete h accepted
  rw [ok] at step
  cases step
  exact ⟨_,_,accepted,out⟩

end Program.ActivateTransition
