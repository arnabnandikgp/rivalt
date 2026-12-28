import TickProof
import WideDivide

namespace Program.TickRound
open LeanSVM LeanSVM.Verify Venue WideMemory WideOperation WideStep WideDivide

/-! The sign correction is performed after the unsigned division.
An inexact negative result needs one additional unit before negation. -/
def finish (q r a : Ptr) (negative : Bool) : SolanaM Unit := do
  if negative then
    if !(← Wide.zero r) then Wide.add q q a
    Wide.negate q q

def rounded (q r : Nat) (negative : Bool) : Int :=
  if negative then -(q : Int) - (if r == 0 then 0 else 1) else q

theorem exactFloor (x d : Nat) (negative : Bool) (fit : x < 2^128) (pos : 0 < d) :
    rounded (x/d) (x%d) negative = (if negative then -(x : Int) else x) / d := by
  rw [← TickProof.floorExact _ _ _ fit pos,TickProof.floorTick,
    WideProof.scanExact 1 d pos pos 128 x fit,Nat.mul_one]
  rfl

variable {s : SvmState} {q r a : Ptr}

theorem run (fq : Fits q) (one : value s a = 1) (negative : Bool) :
    Writes s (finish q r a negative) q (pack (rounded (value s q) (value s r) negative)) := by
  have bound := size s q
  cases negative
  · refine ⟨s,rfl,?_,fun _ _ => rfl,rfl,rfl⟩
    simp only [pack,rounded,Bool.false_eq_true,ite_false]
    omega
  by_cases z : value s r = 0
  · obtain ⟨v,last,out⟩ := WideOperation.negate s fq q
    refine ⟨v,?_,?_⟩
    · simp only [finish,ite_true,Bind.bind,SolanaM.bind,WideOperation.zero,z,decide_true,
        Bool.not_true,Bool.false_eq_true,ite_false,Pure.pure,last]
    · suffices pack (rounded (value s q) (value s r) true) =
          (2^128-value s q)%2^128 by rw [this]; exact out
      simp only [rounded,pack,ite_true,z,beq_self_eq_true]
      omega
  · obtain ⟨u,first,incr⟩ := WideOperation.add s fq q a
    obtain ⟨v,last,out⟩ := WideOperation.negate u fq q
    refine ⟨v,?_,?_⟩
    · simp only [finish,ite_true,Bind.bind,SolanaM.bind,WideOperation.zero,decide_eq_false z,
        Bool.not_false,first,last]
    · rw [incr.eq,one] at out
      suffices pack (rounded (value s q) (value s r) true) =
          (2^128-(value s q+1)%2^128)%2^128 by rw [this]; exact incr.append out
      simp only [rounded,pack,ite_true,beq_iff_eq,ite_eq_right z]
      omega

end Program.TickRound
