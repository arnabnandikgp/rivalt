import FeeOpenRule

namespace Program.FeeOpenPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (selected header seeds cost result attempt commit proposed distinct fresh permitted)
variable {n : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {msg : Bytes} {rows : List Row}
    {bump : UInt8}

theorem proposedIff :
    proposed rt msg a b d sys = some bump ↔
    selected msg ∧ distinct a b d sys ∧ header rt a b ∧ fresh d sys ∧
      rt.find (seeds b.raw msg) = some (d.raw.account.key,bump) := by
  simp only [proposed,Bind.bind,Option.bind_eq_some_iff,guard]
  split
  · rename_i ok
    obtain ⟨sel,dist,head,fresh⟩ := ok
    rw [and_iff_right sel,and_iff_right dist,and_iff_right head,and_iff_right fresh]
    simp
  · rename_i no
    constructor
    · simp
    · rintro ⟨sel,dist,head,fr,_⟩
      exact (no ⟨sel,dist,head,fr⟩).elim

theorem requested :
    attempt rt msg [a,b,d,sys] = some rows ↔
    ∃ n, proposed rt msg a b d sys = some n ∧ permitted rt msg a b ∧
      result rt msg a b d sys n = rows := by
  simp only [attempt,Bind.bind,Option.bind_eq_some_iff]
  apply exists_congr
  intro n
  by_cases h : permitted rt msg a b
  · simp only [guard,ite_eq_left h,and_iff_right h]
    simp
  · simp only [guard,h,false_and]
    simp

theorem paid (pay : cost rt ≤ a.funds.toNat) :
    (UInt64.ofNat (a.funds.toNat-cost rt)).toNat + (UInt64.ofNat (cost rt)).toNat =
    a.funds.toNat := by
  have := UInt64.toNat_lt a.funds
  rw [UInt64.toNat_ofNat',UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),
    Nat.mod_eq_of_lt (by omega)]
  omega

theorem returned (provisional : attempt rt msg [a,b,d,sys] = some rows) :
    commit rt msg [a,b,d,sys] =
      if a.funds.toNat = cost rt ∨ cost rt + 128*rt.rate ≤ a.funds.toNat then
        some rows else none := by
  obtain ⟨n,_,permit,rfl⟩ := requested.mp provisional
  have low := permit.1
  have := UInt64.toNat_lt a.funds
  have rem : (UInt64.ofNat (a.funds.toNat-cost rt)).toNat = a.funds.toNat-cost rt := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have ok : UInt64.ofNat (a.funds.toNat-cost rt) = 0 ∨
      128*rt.rate ≤ (UInt64.ofNat (a.funds.toNat-cost rt)).toNat ↔
      a.funds.toNat = cost rt ∨ cost rt+128*rt.rate ≤ a.funds.toNat := by
    rw [← UInt64.toNat_inj,rem,UInt64.toNat_zero]
    omega
  rw [commit,provisional]
  change (if UInt64.ofNat (a.funds.toNat-cost rt) = 0 ∨
      128*rt.rate ≤ (UInt64.ofNat (a.funds.toNat-cost rt)).toNat then
        some (result rt msg a b d sys n) else none) = _
  split
  · rename_i h
    rw [ite_eq_left (ok.mp h)]
  · rename_i h
    rw [ite_eq_right (mt ok.mpr h)]

end Program.FeeOpenPlan
