import Collect
import Venue.Portfolio

namespace Program.CollectProof
open LeanSVM Venue

/-! Long division by the two local denominators. The high word is the
initial remainder, followed by four 16-bit digits from the low word. -/

theorem digit (prefixValue d x : Nat) (pos : 0 < d) (bound : d ≤ 10^12)
    (small : x < 65536) :
    let next := prefixValue * 65536 + x
    let z := prefixValue % d * 65536 + x
    z < 2^64 ∧ z / d < 65536 ∧
      next / d = (prefixValue / d) * 65536 + z / d ∧ next % d = z % d := by
  intro next z
  have h := Nat.mod_lt prefixValue pos
  have hn : next = z + d * (prefixValue / d * 65536) := by
    unfold next z
    rw [← Nat.mul_assoc d]
    have := Nat.div_add_mod prefixValue d
    omega
  have hz : z < 65536*d := by unfold z; omega
  rw [hn,Nat.add_mul_div_left _ _ pos,Nat.add_mul_mod_self_left]
  exact ⟨by omega, (Nat.div_lt_iff_lt_mul pos).mpr hz, by omega, rfl⟩

def longDivision (hi lo d : Nat) :=
  let a := hi * 65536 + lo / 2^48
  let b := (a % d) * 65536 + lo / 2^32 % 65536
  let c := (b % d) * 65536 + lo / 2^16 % 65536
  let e := (c % d) * 65536 + lo % 65536
  ((((a/d)*65536 + b/d)*65536 + c/d)*65536 + e/d, e % d)

theorem exactDivision (hi lo d : Nat) (small : hi < d) (low : lo < 2^64)
    (bound : d ≤ 10^12) :
    longDivision hi lo d = ((hi * 2^64 + lo) / d, (hi * 2^64 + lo) % d) := by
  have pos : 0 < d := by omega
  have h0 := digit hi d (lo / 2^48) pos bound (by omega)
  have h1 := digit (hi * 65536 + lo / 2^48) d (lo / 2^32 % 65536) pos bound (by omega)
  have h2 := digit (hi * 2^32 + lo / 2^32) d (lo / 2^16 % 65536) pos bound (by omega)
  have h3 := digit (hi * 2^48 + lo / 2^16) d (lo % 65536) pos bound (by omega)
  dsimp only at h0 h1 h2 h3
  rw [Nat.mod_eq_of_lt small, Nat.div_eq_of_lt small, Nat.zero_mul, Nat.zero_add] at h0
  rw [show (hi*65536+lo/2^48)*65536+lo/2^32%65536 = hi*2^32+lo/2^32 by omega,
      h0.2.2.2] at h1
  rw [show (hi*2^32+lo/2^32)*65536+lo/2^16%65536 = hi*2^48+lo/2^16 by omega,
      h1.2.2.1, h1.2.2.2] at h2
  rw [show (hi*2^48+lo/2^16)*65536+lo%65536 = hi*2^64+lo by omega,
      h2.2.2.1, h2.2.2.2] at h3
  rw [h3.2.2.1,h3.2.2.2]
  rfl

open Portfolio

def affordable (cash held amount debit margin loss : UInt64) : Prop :=
  cash ≤ 1000000000000000 ∧ held ≤ cash ∧ 0 < amount ∧ amount ≤ cash-held ∧
  debit ≤ cash-held-amount ∧ margin ≤ cash-held-amount-debit ∧
  loss ≤ cash-held-amount-debit-margin

theorem budget (cash held amount debit margin loss : UInt64) :
    affordable cash held amount debit margin loss ↔
      cash.toNat ≤ 10^15 ∧ 0 < amount.toNat ∧
      held.toNat + amount.toNat + debit.toNat + margin.toNat + loss.toNat ≤ cash.toNat := by
  have cap : (1000000000000000 : UInt64).toNat = 10^15 := rfl
  have zero : (0 : UInt64).toNat = 0 := rfl
  have exact (hr : held ≤ cash) (ha : amount ≤ cash-held) (hd : debit ≤ cash-held-amount)
      (hm : margin ≤ cash-held-amount-debit) :
      (cash-held-amount-debit-margin).toNat =
        cash.toNat-held.toNat-amount.toNat-debit.toNat-margin.toNat := by
    rw [UInt64.toNat_sub_of_le _ _ hm, UInt64.toNat_sub_of_le _ _ hd,
      UInt64.toNat_sub_of_le _ _ ha, UInt64.toNat_sub_of_le _ _ hr]
  constructor
  · rintro ⟨h,hr,hp,ha,hd,hm,hl⟩
    rw [UInt64.le_iff_toNat_le, exact hr ha hd hm] at hl
    rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ hd, UInt64.toNat_sub_of_le _ _ ha,
      UInt64.toNat_sub_of_le _ _ hr] at hm
    rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ ha, UInt64.toNat_sub_of_le _ _ hr] at hd
    rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ hr] at ha
    rw [UInt64.le_iff_toNat_le] at h hr
    rw [UInt64.lt_iff_toNat_lt] at hp
    omega
  · rintro ⟨h,hp,hb⟩
    have hr : held ≤ cash := by rw [UInt64.le_iff_toNat_le]; omega
    have ha : amount ≤ cash-held := by
      rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ hr]; omega
    have hd : debit ≤ cash-held-amount := by
      rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ ha, UInt64.toNat_sub_of_le _ _ hr]; omega
    have hm : margin ≤ cash-held-amount-debit := by
      rw [UInt64.le_iff_toNat_le, UInt64.toNat_sub_of_le _ _ hd,
        UInt64.toNat_sub_of_le _ _ ha, UInt64.toNat_sub_of_le _ _ hr]; omega
    refine ⟨by rw [UInt64.le_iff_toNat_le]; omega,hr,by rw [UInt64.lt_iff_toNat_lt]; omega,ha,hd,hm,?_⟩
    rw [UInt64.le_iff_toNat_le, exact hr ha hd hm]
    omega

theorem portfolio (cash held amount debit margin loss : UInt64) (xs : List Row)
    (len : xs.length ≤ 16) (order : xs.Pairwise (fun x y => x.market < y.market))
    (validRows : ∀ x ∈ xs, valid x = true)
    (charges : debit.toNat = Rivalt.Cash.atoms (debt xs))
    (risk : margin.toNat = initial xs)
    (negative : loss.toNat = -(Rivalt.Risk.losses (claims xs) / unit)) :
    affordable cash held amount debit margin loss ↔
      plan cash.toNat held.toNat amount.toNat xs =
        some ((cash.toNat : Int) - debit.toNat, collections xs) := by
  rw [budget, admission]
  simp only [capacity,Rivalt.Cash.cap,Rivalt.Pilot.cap]
  constructor
  · intro h
    exact ⟨by omega, by omega, by omega, len, order, validRows, by omega, by omega, trivial⟩
  · rintro ⟨h,_,hp,_,_,_,ha,_⟩
    omega

instance (cash held amount debit margin loss : UInt64) :
    Decidable (affordable cash held amount debit margin loss) := by
  unfold affordable
  infer_instance

theorem admitStep (s : SvmState) (ctx cash held amount debit margin loss : Ptr)
    (debtRead : Collect.ceiling (ctx+80) 1000000000000 s = .ok debit s)
    (initialRead : Collect.ceiling (ctx+96) 10000000000 s = .ok margin s)
    (lossRead : Collect.ceiling (ctx+112) 1000000000000 s = .ok loss s) :
    Collect.admit ctx cash held amount s =
      (if _ : affordable cash held amount debit margin loss then .ok (cash-debit) s
       else .err 6012 s) := by
  by_cases h : ((cash ≤ 1000000000000000 ∧ held ≤ cash) ∧ amount > 0) ∧ amount ≤ cash-held
  · by_cases k : (debit ≤ cash-held-amount ∧ margin ≤ cash-held-amount-debit) ∧
        loss ≤ cash-held-amount-debit-margin
    · have yes : affordable cash held amount debit margin loss :=
        ⟨h.1.1.1,h.1.1.2,h.1.2,h.2,k.1.1,k.1.2,k.2⟩
      simp [Collect.admit, Bind.bind, SolanaM.bind, SolanaM.require, SolanaM.pure,
        Pure.pure, h, debtRead, initialRead, lossRead, k, yes]
    · have no : ¬ affordable cash held amount debit margin loss := by
        intro a
        exact k ⟨⟨a.2.2.2.2.1,a.2.2.2.2.2.1⟩,a.2.2.2.2.2.2⟩
      simp [Collect.admit, Bind.bind, SolanaM.bind, SolanaM.require, SolanaM.pure,
        SolanaM.fail, h, debtRead, initialRead, lossRead, k, no]
  · have no : ¬ affordable cash held amount debit margin loss := by
      intro a
      exact h ⟨⟨⟨a.1,a.2.1⟩,a.2.2.1⟩,a.2.2.2.1⟩
    simp [Collect.admit, Bind.bind, SolanaM.bind, SolanaM.require, SolanaM.fail, h, no]

end Program.CollectProof
