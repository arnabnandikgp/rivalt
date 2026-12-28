import Cash
import Venue.CashEntry

namespace Program.CashProof
open LeanSVM Venue Custody

def balances (s : SvmState) (m l v : Ptr) : State :=
  ⟨s.readU64 (m+83), s.readU64 (l+44), s.readU64 (l+52), s.readU64 (l+60), s.readU64 (v+64)⟩

def allowed (a : State) (n : UInt64) (w : Bool) : Prop :=
  0 < n ∧ n ≤ limit ∧ backed a ∧
    (if w then n ≤ a.cash else
      n ≤ limit-a.active ∧ n ≤ largest-a.vault ∧ n ≤ limit-a.active-a.fees-a.settlement)

theorem step (s : SvmState) (m l v n : Ptr) (w : Bool) :
    Cash.admit m l v n w s = .ok () s ↔ allowed (balances s m l v) n w := by
  by_cases hn : n > 0 ∧ n ≤ 1000000000000000
  case neg =>
    simp [Cash.admit, Bind.bind, SolanaM.bind, SolanaM.require, Cash.cap, hn, SolanaM.fail,
      allowed, limit, ← and_assoc]
  by_cases ha : ((s.readU64 (l+44) ≤ 1000000000000000 ∧
      s.readU64 (l+52) ≤ 1000000000000000 - s.readU64 (l+44)) ∧
      s.readU64 (l+60) ≤ 1000000000000000 - s.readU64 (l+44) - s.readU64 (l+52)) ∧
      s.readU64 (l+44) + s.readU64 (l+52) + s.readU64 (l+60) ≤ s.readU64 (v+64)
  case neg =>
    simp [Cash.admit, Bind.bind, SolanaM.bind, SolanaM.require, Cash.cap, hn, ha, SolanaM.fail,
      SolanaM.pure, loadU64, rawLoadU64, allowed, balances, backed, total, limit] <;> grind
  by_cases hc : s.readU64 (m+83) ≤ s.readU64 (l+44)
  case neg =>
    simp [Cash.admit, Bind.bind, SolanaM.bind, SolanaM.require, Cash.cap, hn, ha, hc,
      SolanaM.fail, SolanaM.pure, loadU64, rawLoadU64, allowed, balances, backed]
  cases w <;>
    simp [Cash.admit, Cash.cap, Bind.bind, SolanaM.bind, SolanaM.require, SolanaM.pure,
      loadU64, rawLoadU64, allowed, balances, backed, total, limit, largest, hn, ha, hc]
  · by_cases h : n ≤ 1000000000000000 - s.readU64 (l+44) ∧
        n ≤ 18446744073709551615 - s.readU64 (v+64)
    · by_cases k : n ≤ 1000000000000000 - s.readU64 (l+44) - s.readU64 (l+52) - s.readU64 (l+60) <;>
        simp [h, k, SolanaM.pure, SolanaM.fail] <;> grind
    · simp [h, SolanaM.fail] <;> grind
  · by_cases h : n ≤ s.readU64 (m+83) <;> simp [h, SolanaM.pure, SolanaM.fail]

theorem acceptance (a : State) (n : UInt64) (w : Bool) :
    allowed a n w ↔ (Rivalt.Cash.move (project a) (delta n w)).isSome = true := by
  have hl : limit.toNat = 1000000000000000 := rfl
  have hm : largest.toNat = 18446744073709551615 := rfl
  have hv : a.vault ≤ largest := by
    rw [UInt64.le_iff_toNat_le]
    have := a.vault.toNat_lt
    omega
  by_cases hb : backed a = true
  · have ready := (backed_iff a).mp hb
    simp only [allowed,hb,Rivalt.Cash.move,ready,true_and]
    simp only [Rivalt.Cash.ready,project,Rivalt.Cash.cap,Rivalt.Cash.max64,
      Rivalt.Pilot.cap,Rivalt.Pilot.max64] at ready
    have ha : a.active ≤ limit := by rw [UInt64.le_iff_toNat_le]; omega
    have hf : a.fees ≤ limit - a.active := by
      rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ ha]
      omega
    have hp : a.settlement ≤ limit - a.active - a.fees := by
      rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ hf, UInt64.toNat_sub_of_le _ _ ha]
      omega
    cases w <;>
      simp only [Bool.false_eq_true, ite_false, ite_true, delta, project, Rivalt.Cash.cap,
        Rivalt.Cash.max64, Rivalt.Pilot.cap, Rivalt.Pilot.max64, UInt64.le_iff_toNat_le,
        UInt64.lt_iff_toNat_lt, UInt64.toNat_sub_of_le _ _ hp, UInt64.toNat_sub_of_le _ _ hf,
        UInt64.toNat_sub_of_le _ _ ha, UInt64.toNat_sub_of_le _ _ hv, UInt64.toNat_zero] <;>
      split <;> simp only [Option.isSome_some, Option.isSome_none, Bool.false_eq_true,
        iff_true, iff_false] <;> omega
  · have bad := mt (backed_iff a).mpr hb
    simp [allowed,hb,Rivalt.Cash.move,bad]

theorem exactGuard (s : SvmState) (m l v n : Ptr) (w : Bool) :
    Cash.admit m l v n w s = .ok () s ↔
      (plan (balances s m l v) n w).isSome = true := by
  rw [step, acceptance, ← plan_refines, Option.isSome_map]

end Program.CashProof
