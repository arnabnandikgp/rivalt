import WideOperation

namespace Program.WideRemainder
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage WideMemory WideOperation

/-! Double the current remainder, conditionally add the numerator,
then perform the two in-place denominator corrections. -/

def extend (r a bit : Ptr) : SolanaM Unit := do
  Wide.add r r r
  if bit != 0 then Wide.add r r a

def correct (r d : Ptr) : SolanaM UInt64 := do
  let first := !(← Wide.less r d)
  if first then Wide.sub r r d
  let second := !(← Wide.less r d)
  if second then Wide.sub r r d
  return if second then 2 else if first then 1 else 0

def bval (bit : Ptr) : Nat := if bit = 0 then 0 else 1

variable {s : SvmState} {r a d : Ptr}

theorem extended (fr : Fits r) (fa : Fits a) (ra : Apart r a) (bit : Ptr)
    (room : 2*value s r+bval bit*value s a < 2^128) :
    Writes s (extend r a bit) r (2*value s r+bval bit*value s a) := by
  obtain ⟨u,op,out⟩ := WideOperation.add s fr r r
  rw [Nat.mod_eq_of_lt (by omega : value s r+value s r < 2^128),← Nat.two_mul] at out
  by_cases z : bit = 0
  · subst bit
    simp only [bval,ite_true,Nat.zero_mul,Nat.add_zero]
    refine ⟨u,?_,out⟩
    simp only [extend,Bind.bind,SolanaM.bind,op,bne_self_eq_false,Bool.false_eq_true,ite_false]
    rfl
  · obtain ⟨t,last,h⟩ := WideOperation.add u fr r a
    simp only [bval,ite_eq_right z,Nat.one_mul] at room ⊢
    rw [out.eq,out.other fa ra,Nat.mod_eq_of_lt room] at h
    refine ⟨t,?_,out.append h⟩
    simp only [extend,Bind.bind,SolanaM.bind,op,bne_iff_ne,ite_eq_left z,last]

theorem subtract (fr : Fits r) (le : value s d ≤ value s r) :
    Writes s (Wide.sub r r d) r (value s r-value s d) := by
  have bound := size s r
  have out := WideOperation.sub s fr r d
  rw [Nat.add_sub_assoc le,Nat.add_mod_left,Nat.mod_eq_of_lt (by omega : value s r-value s d < 2^128)] at out
  exact out

theorem corrected (s : SvmState) (fr : Fits r) (fd : Fits d) (rd : Apart r d) :
    let k := WideProof.digit (value s r) (value s d)
    ∃ t, correct r d s = .ok (UInt64.ofNat k) t ∧ Stored s t r (value s r-k*value s d) := by
  dsimp only [WideProof.digit]
  by_cases first : value s r < value s d
  · rw [ite_eq_left first,Nat.zero_mul,Nat.sub_zero]
    refine ⟨s,?_,rfl,fun _ _ => rfl,rfl,rfl⟩
    simp only [correct,Bind.bind,SolanaM.bind,less,first,decide_true,Bool.not_true,
      Bool.false_eq_true,ite_false,Pure.pure,SolanaM.pure]
    rfl
  · rw [ite_eq_right first]
    obtain ⟨u,op,out⟩ := subtract fr (Nat.le_of_not_gt first)
    have den := out.other fd rd
    by_cases second : value s r-value s d < value s d
    · rw [ite_eq_left second,Nat.one_mul]
      refine ⟨u,?_,out⟩
      simp only [correct,Bind.bind,SolanaM.bind,less,first,decide_false,Bool.not_false,ite_true,
        op,out.eq,den,second,decide_true,Bool.not_true,Bool.false_eq_true,ite_false,Pure.pure,SolanaM.pure]
      rfl
    · rw [ite_eq_right second]
      have le : value u d ≤ value u r := by rw [out.eq,den];omega
      obtain ⟨t,last,w⟩ := subtract fr le
      rw [out.eq,den,Nat.sub_sub,← Nat.two_mul] at w
      refine ⟨t,?_,out.append w⟩
      simp only [correct,Bind.bind,SolanaM.bind,less,first,decide_false,Bool.not_false,ite_true,
        op,out.eq,den,second,last,Pure.pure,SolanaM.pure]
      rfl

end Program.WideRemainder
