import CollectBounds

namespace Program.CollectPosition
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory OwnerImage GovernInput CollectLeg CollectMagnitudes GovernCheck

/-! Recover the checks in order. A zero-size position needs no
scratch space. The nonzero path spends 48 bytes. -/
def nonzero (slot n : Ptr) (neg : Bool) : SolanaM Unit := do
  let b ← stackAlloc 48
  prepare b slot n
  CollectBounds.check b slot n neg

def zero (slot : Ptr) : SolanaM Unit := do
  SolanaM.require ((← Wide.zero (slot+12)) && (← Wide.zero (slot+28))) 6012

theorem split (slot n : Ptr) (neg : Bool) :
    Collect.position slot n neg = (do
      SolanaM.require (n <= 100000000) 6012
      Collect.coefficient (slot+44)
      Collect.coefficient (slot+60)
      if n == 0 then zero slot else nonzero slot n neg : SolanaM Unit) := by
  simp only [Collect.position,nonzero,zero,prepare,CollectBounds.check,GovernRole.assoc]

variable {s : SvmState} {n slot : Ptr} {neg : Bool}

theorem run (sp : Space s slot) (q : n.toNat = (leg s slot).q.natAbs)
    (sign : neg = true ↔ (leg s slot).q < 0) (pos : 0 < n.toNat) (lim : n.toNat ≤ 100000000) :
    Spec s (nonzero slot n neg s) 48 (Aligned (leg s slot)) := by
  let b := s.stackSp-48
  have level : b.toNat + 48 = s.stackSp.toNat := by
    have room := sp.room
    rw [show b = s.stackSp - 48 from rfl,UInt64.toNat_sub_of_le s.stackSp 48
      (UInt64.le_iff_toNat_le.mpr room),show (48 : Ptr).toNat = 48 by rfl]
    omega
  obtain ⟨u,op,c,frame⟩ := build sp level q lim
  have alloc : stackAlloc 48 s = .ok b {s with stackSp := b} := rfl
  have ok (t : SvmState) : nonzero slot n neg s = .ok () t ↔ Aligned (leg s slot) ∧ t = u := by
    simp only [nonzero,Bind.bind,SolanaM.bind,alloc,op]
    exact CollectBounds.accepted c q sign pos lim t
  refine ⟨⟨?_,fun h => ⟨u,(ok _).mpr ⟨h,rfl⟩⟩⟩,?_⟩
  · rintro ⟨v,h⟩
    exact ((ok v).mp h).1
  · intro v h
    rw [((ok v).mp h).2];exact frame

def tail (slot n : Ptr) (neg : Bool) :=
  if n == 0 then zero slot else nonzero slot n neg

def used (n : Ptr) : Nat := if n = 0 then 0 else 48

def Shape (l : Risk.Leg) :=
  if l.q = 0 then l.basis = 0 ∧ l.checkpoint = 0 else Aligned l

theorem shape (sp : Space s slot) (q : n.toNat = (leg s slot).q.natAbs)
    (sign : neg = true ↔ (leg s slot).q < 0) (lim : n.toNat ≤ 100000000) :
    Spec s (tail slot n neg s) (used n) (Shape (leg s slot)) := by
  by_cases h : n = 0
  · have flat : (leg s slot).q = 0 := by rw [h,UInt64.toNat_zero] at q;omega
    rw [tail,used,Shape,ite_eq_left h,ite_eq_left flat,ite_eq_left (beq_iff_eq.mpr h)]
    apply asSpec
    intro t
    simp only [zero,Bind.bind,SolanaM.bind,WideOperation.zero,require_ok_iff,
      Bool.and_eq_true,decide_eq_true_eq,leg,signedZero]
  · have pos : 0 < n.toNat := Nat.pos_of_ne_zero (fun z => h (UInt64.toNat_inj.mp z))
    have ne : (leg s slot).q ≠ 0 := by omega
    rw [tail,used,Shape,ite_eq_right h,ite_eq_right ne,ite_eq_right (mt beq_iff_eq.mp h)]
    exact run sp q sign pos lim

theorem checked (sp : Space s slot) (q : n.toNat = (leg s slot).q.natAbs)
    (sign : neg = true ↔ (leg s slot).q < 0) :
    Spec s (Collect.position slot n neg s) (used n) (validLeg (leg s slot) = true) := by
  rw [split,CollectLeg.valid,Good,← q]
  by_cases cap : n.toNat ≤ 100000000
  · apply before
    · intro t
      rw [require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le]
      rfl
    apply before
    · intro t
      rw [CollectCoefficient.check,require_ok_iff];rfl
    apply before
    · intro t
      rw [CollectCoefficient.check,require_ok_iff];rfl
    exact shape sp q sign cap
  · have fail : SolanaM.require (n <= 100000000) 6012 s = .err 6012 s := by
      have bad : ¬ n ≤ 100000000 := fun e => cap (UInt64.le_iff_toNat_le.mp e)
      simp only [SolanaM.require,decide_eq_true_eq,ite_eq_right bad]
      rfl
    simp only [Bind.bind,SolanaM.bind,fail]
    exact ⟨⟨by rintro ⟨_,h⟩;contradiction,fun h => (cap h.1).elim⟩,by intros;contradiction⟩

theorem serialized {m : CashWire.Raw} {p : Ptr} (im : BytesAt s p m.data)
    (len : m.data.length = 1698) (i : Nat) (h : i < 16)
    (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ p.toNat) :
    let slot := p+UInt64.ofNat (154+96*i)
    let q := s.readU64 (slot+4)
    Spec s (Collect.position slot (size q) (short q) s) (used (size q))
      (validLeg (RiskWire.readLeg m i) = true) := by
  intro slot q
  have limit := im.1
  have off : slot.toNat = p.toNat + (154+96*i) :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have space : Space s slot := ⟨room,by omega,by omega⟩
  rw [← decoded im len i h]
  exact checked space (quantity q).1 (quantity q).2

end Program.CollectPosition
