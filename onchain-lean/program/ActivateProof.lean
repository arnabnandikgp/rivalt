import Activate
import OwnerProof
import StoreImage
import Venue.Activation

namespace Program.ActivateProof
open LeanSVM LeanSVM.Verify Venue Wire CashWire Owner

/-! Link the activation checks to signed integer limits and complete
coverage of the four shards. The high word controls the sign. -/
def pair (lo hi : UInt64) : Int :=
  let unsigned : Int := lo.toNat + 2^64 * (hi.toNat : Int)
  if hi.toNat < 2^63 then unsigned else unsigned - 2^128

theorem ifTrue {p : Prop} [Decidable p] (a b : Bool) :
    (if p then a else b) = true ↔ (p ∧ a = true) ∨ (¬p ∧ b = true) := by
  by_cases h : p <;> simp [h]

theorem index (lo hi : UInt64) :
    Activate.inRange lo hi 0x35c9adc5dea00000 0x36 = true ↔
    -(10^21) ≤ pair lo hi ∧ pair lo hi ≤ 10^21 := by
  have h := hi.toNat_lt
  have l := lo.toNat_lt
  simp only [Activate.inRange,pair,ifTrue,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,
    Bool.or_eq_true,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,← UInt64.toNat_inj,
    show (0x8000000000000000:UInt64).toNat = 2^63 by rfl,
    show (0x36:UInt64).toNat = 54 by rfl,
    show (0x35c9adc5dea00000:UInt64).toNat = 0x35c9adc5dea00000 by rfl,
    show (0-0x36-1:UInt64).toNat = 0xffffffffffffffc9 by rfl,
    show (0-0x35c9adc5dea00000:UInt64).toNat = 0xca36523a21600000 by rfl]
  omega

theorem price (lo hi : UInt64) :
    Activate.inRange lo hi 0xc69b5a63f9a49c2c 0x8637bd05af6 = true ↔
    -(2^127) ≤ pair lo hi * 10^6 ∧ pair lo hi * 10^6 < 2^127 := by
  have h := hi.toNat_lt
  have l := lo.toNat_lt
  simp only [Activate.inRange,pair,ifTrue,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,
    Bool.or_eq_true,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,← UInt64.toNat_inj,
    show (0x8000000000000000:UInt64).toNat = 2^63 by rfl,
    show (0x8637bd05af6:UInt64).toNat = 0x8637bd05af6 by rfl,
    show (0xc69b5a63f9a49c2c:UInt64).toNat = 0xc69b5a63f9a49c2c by rfl,
    show (0-0x8637bd05af6-1:UInt64).toNat = 0xfffff79c842fa509 by rfl,
    show (0-0xc69b5a63f9a49c2c:UInt64).toNat = 0x3964a59c065b63d4 by rfl]
  omega

theorem consistent (atoms fills : UInt64) :
    Activate.consistent atoms fills = true ↔
    (atoms = 0 ∧ fills = 0) ∨ (0 < fills ∧ fills ≤ atoms) := by
  rw [Activate.consistent,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,Bool.eq_iff_iff]
  simp only [beq_iff_eq,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,
    ← UInt64.toNat_inj,UInt64.toNat_zero]
  omega

theorem coverage (a b c d : Fin 4) :
    ((1:UInt64) <<< UInt64.ofNat a.val ||| 1 <<< UInt64.ofNat b.val |||
      1 <<< UInt64.ofNat c.val ||| 1 <<< UInt64.ofNat d.val) = 15 ↔
    ∀ i : Fin 4, i = a ∨ i = b ∨ i = c ∨ i = d := by
  revert a b c d
  decide

def started (s : SvmState) (st a rev : Ptr) : SvmState :=
  ((s.writeU64 (st+42) (rev+1)).writeU8 (st+50) 2).writeU64 (a+169) (rev+1)

theorem keep (s : SvmState) (st a rev : Ptr)
    (space : st.toNat+51 ≤ 2^64) (risk : a.toNat+243 ≤ 2^64)
    (disjoint : st.toNat+51 ≤ a.toNat ∨ a.toNat+243 ≤ st.toNat) :
    (started s st a rev).readU64 (a+230) = s.readU64 (a+230) := by
  have addr (p : Ptr) (i : Nat) (h : p.toNat+i < 2^64) :
      (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap h
  have p : (st+42).toNat = st.toNat+42 := addr _ 42 (by omega)
  have q : (st+50).toNat = st.toNat+50 := addr _ 50 (by omega)
  have r : (a+169).toNat = a.toNat+169 := addr _ 169 (by omega)
  have t : (a+230).toNat = a.toNat+230 := addr _ 230 (by omega)
  rw [started,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
    MemBytes.readU64_writeU8_disj _ _ _ _ (by omega) (by omega),
    MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]

theorem transition (s t : SvmState) (st a rev : Ptr)
    (space : st.toNat+51 ≤ 2^64) (risk : a.toNat+243 ≤ 2^64)
    (disjoint : st.toNat+51 ≤ a.toNat ∨ a.toNat+243 ≤ st.toNat)
    (allowed : Activate.ordinary a rev s = .ok () t)
    (revision : t.readU64 (st+42) = s.readU64 (st+42))
    (sequence : t.readU64 (a+230) = s.readU64 (a+230)) :
    Activate.transition st a rev s =
      if (s.readU8 (st+50) == 0 || s.readU8 (st+50) == 3) && s.readU64 (st+42) == rev then
        match Transfer.next rev with
        | none => .err 6010 t
        | some _ =>
          let u := started t st a rev
          match Transfer.next (s.readU64 (a+230)) with
          | none => .err 6010 u
          | some next => .ok () (u.writeU64 (a+230) next)
      else .err 6007 s := by
  by_cases h : ((s.readU8 (st+50) == 0 || s.readU8 (st+50) == 3) &&
      s.readU64 (st+42) == rev) = true
  · have eq := beq_iff_eq.mp (Bool.and_eq_true _ _ |>.mp h).2
    simp only [Activate.transition,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU64,rawLoadU64,
      SolanaM.require,h,ite_true,SolanaM.pure,allowed,OwnerProof.bumpStep,revision.trans eq]
    cases next : Transfer.next rev with
    | none => rfl
    | some v =>
      have val : v = rev+1 := by
        simp only [Transfer.next] at next
        split at next <;> simp at next
        exact next.symm
      subst v
      have hseq := (keep t st a rev space risk disjoint).trans sequence
      unfold started at hseq
      simp only [storeU8,rawStoreU8,storeU64,rawStoreU64,hseq]
      rfl
  · simp only [Activate.transition,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,loadU64,rawLoadU64,
      SolanaM.require,h,Bool.false_eq_true,ite_false,SolanaM.fail]

end Program.ActivateProof
