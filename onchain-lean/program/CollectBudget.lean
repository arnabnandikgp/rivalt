import CollectCeiling

namespace Program.CollectBudget
open LeanSVM CollectCeiling

/-! All three rounded charges are unbounded here. The portfolio
budget itself implies that a successful charge fits in one word. -/
def Enough (cash held amount : Ptr) (x y z : Nat) :=
  cash.toNat ≤ 10^15 ∧ 0 < amount.toNat ∧
  held.toNat + amount.toNat + x + y + z ≤ cash.toNat

instance (cash held amount : Ptr) (x y z : Nat) : Decidable (Enough cash held amount x y z) := by
  unfold Enough
  infer_instance

theorem overflow (s : SvmState) (ctx cash held amount : Ptr) (x y z : Nat)
    (debit : Collect.ceiling (ctx+80) 1000000000000 s = answer s x)
    (risk : Collect.ceiling (ctx+96) 10000000000 s = answer s y)
    (loss : Collect.ceiling (ctx+112) 1000000000000 s = answer s z)
    (big : ¬ (x < 2^64 ∧ y < 2^64 ∧ z < 2^64)) :
    Collect.admit ctx cash held amount s = .err 6012 s := by
  by_cases h : ((cash ≤ 1000000000000000 ∧ held ≤ cash) ∧ amount > 0) ∧ amount ≤ cash-held
  · by_cases hx : x < 2^64
    · by_cases hy : y < 2^64
      · have hz : ¬ z < 2^64 := by omega
        simp [Collect.admit,Bind.bind,SolanaM.bind,SolanaM.require,h,SolanaM.pure,
          debit,risk,loss,answer,hx,hy,hz]
      · simp [Collect.admit,Bind.bind,SolanaM.bind,SolanaM.require,h,SolanaM.pure,
          debit,risk,answer,hx,hy]
    · simp [Collect.admit,Bind.bind,SolanaM.bind,SolanaM.require,h,SolanaM.pure,
        debit,answer,hx]
  · simp [Collect.admit,Bind.bind,SolanaM.bind,SolanaM.require,h,SolanaM.fail]

theorem result (s : SvmState) (ctx cash held amount : Ptr) (x y z : Nat)
    (debit : Collect.ceiling (ctx+80) 1000000000000 s = answer s x)
    (risk : Collect.ceiling (ctx+96) 10000000000 s = answer s y)
    (loss : Collect.ceiling (ctx+112) 1000000000000 s = answer s z) :
    Collect.admit ctx cash held amount s =
      if Enough cash held amount x y z then .ok (UInt64.ofNat (cash.toNat-x)) s
      else .err 6012 s := by
  by_cases fit : x < 2^64 ∧ y < 2^64 ∧ z < 2^64
  · rw [answer,ite_eq_left fit.1] at debit
    rw [answer,ite_eq_left fit.2.1] at risk
    rw [answer,ite_eq_left fit.2.2] at loss
    have exactWord (n : Nat) (h : n < 2^64) : (UInt64.ofNat n).toNat = n := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h]
    have eq := CollectProof.budget cash held amount (UInt64.ofNat x) (UInt64.ofNat y) (UInt64.ofNat z)
    rw [exactWord x fit.1,exactWord y fit.2.1,exactWord z fit.2.2] at eq
    rw [CollectProof.admitStep s ctx cash held amount _ _ _ debit risk loss]
    by_cases h : Enough cash held amount x y z
    · rw [dite_eq_left (eq.mpr h),ite_eq_left h]
      have le : UInt64.ofNat x ≤ cash := by
        rw [UInt64.le_iff_toNat_le,exactWord x fit.1]
        unfold Enough at h;omega
      have value : cash - UInt64.ofNat x = UInt64.ofNat (cash.toNat-x) := by
        rw [← UInt64.toNat_inj,UInt64.toNat_sub_of_le _ _ le,exactWord x fit.1,
          exactWord _ (by have := cash.toNat_lt;omega)]
      rw [value]
    · rw [dite_eq_right (mt eq.mp h),ite_eq_right h]
  · have no : ¬ Enough cash held amount x y z := by unfold Enough;omega
    rw [ite_eq_right no]
    exact overflow s ctx cash held amount x y z debit risk loss fit

end Program.CollectBudget
