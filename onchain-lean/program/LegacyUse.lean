import LegacySearch
import CollectTracked

namespace Program.LegacyUse
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectMask (Tracked)
open CollectTable (Table)
open AccountImage (KeyAt)
open CollectSequence (bind)
variable {s t : SvmState} {first n q pid used m id out : Ptr} {ma : Raw}
    {xs : List Raw} {legacy owner : Key} {prior : List Key}

def Absent (xs : List Raw) (legacy owner : Key) :=
  ∃ x, RiskWire.lookup xs legacy = some x ∧ x.account.program ≠ owner

def Epoch (ma : Raw) (id : Ptr) :=
  0 < (word ma 101).toNat ∧ id.toNat / 64 = (word ma 101).toNat

theorem unique {a b : Ptr} (one : Tracked a xs prior) (two : Tracked b xs prior) : a = b := by
  apply UInt64.toNat_inj.mp
  apply Nat.eq_of_testBit_eq
  intro j
  rw [Bool.eq_iff_iff,one,two]

theorem epoch :
    ((word ma 101 != 0 && (id >>> 6) == word ma 101) = true) ↔ Epoch ma id := by
  rw [Bool.and_eq_true,bne_iff_ne,beq_iff_eq,ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero,
    ← UInt64.toNat_inj,UInt64.toNat_shiftRight,Nat.shiftRight_eq_div_pow]
  exact and_congr (by omega) Iff.rfl

structure Inputs (s : SvmState) (first n q pid used : Ptr) (xs : List Raw)
    (legacy owner : Key) (prior : List Key) : Prop where
  tab : Table s first xs
  size : n.toNat = xs.length
  target : KeyAt s q legacy
  program : KeyAt s pid owner
  bound : xs.length ≤ 64
  distinct : (xs.map (·.account.key)).Nodup
  tracked : Tracked used xs prior

variable (h : Inputs s first n q pid used xs legacy owner prior)
include h

theorem classify :
    (Absent xs legacy owner ∧ ∃ bits, PackedWitness.seek first n q pid used s = .ok bits s ∧
      Tracked bits xs (legacy::prior)) ∨
    (¬ Absent xs legacy owner ∧ PackedWitness.seek first n q pid used s = .err 6025 s) := by
  have step := LegacySearch.found (used := used) h.tab h.size h.target h.program
  cases eq : RiskWire.lookup xs legacy with
  | none =>
    rw [eq] at step
    exact .inr ⟨by simp [Absent,eq],step⟩
  | some x =>
    rw [eq] at step
    obtain ⟨i,small,item,ok⟩ := step
    by_cases same : x.account.program = owner
    · exact .inr ⟨by simp [Absent,eq,same],ok.trans (ite_eq_left same)⟩
    · refine .inl ⟨⟨x,eq,same⟩,_,ok.trans (ite_eq_right same),?_⟩
      rw [← (RiskWire.lookup_bound eq).2]
      exact CollectTracked.add h.distinct h.tracked item
        (CollectLookup.shift _ i (Nat.lt_of_lt_of_le small h.bound))

theorem creation (im : BytesAt s m ma.data) (len : ma.data.length = 1698) :
    PackedWitness.creation m id first n q pid used s = .ok out t ↔
      Epoch ma id ∧ Absent xs legacy owner ∧ Tracked out xs (legacy::prior) ∧ t = s := by
  have seq : loadU64 m 101 s = .ok (word ma 101) s := by
    have rd : s.readU64 (m+101) = word ma 101 := OwnerRead.wordAt im 101 (by omega)
    rw [← rd];rfl
  rw [PackedWitness.creation,bind seq,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,epoch]
  rcases classify h with ⟨allowed,bits,step,tracked⟩|⟨no,err⟩
  · constructor
    · rintro ⟨_,⟨ok,rfl⟩,op⟩
      rw [step] at op
      cases op
      exact ⟨ok,allowed,tracked,rfl⟩
    · rintro ⟨ok,_,marks,rfl⟩
      rw [unique marks tracked];exact ⟨_,⟨ok,rfl⟩,step⟩
  · constructor
    · rintro ⟨_,⟨_,rfl⟩,op⟩
      rw [err] at op
      contradiction
    · exact fun ok => (no ok.2.1).elim

end Program.LegacyUse
