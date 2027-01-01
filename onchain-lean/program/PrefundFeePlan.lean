import PrefundFeeRule

namespace Program.PrefundFeePlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (selected header seeds cost distinct)
open PrefundFeeRule (result attempt commit proposed eligible permitted charge)
variable {n : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {msg : Bytes} {rows : List Row}
    {bump : UInt8}

theorem proposedIff :
    proposed rt msg a b d sys = some bump ↔
    selected msg ∧ distinct a b d sys ∧ header rt a b ∧ eligible d sys ∧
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
    ∃ n, proposed rt msg a b d sys = some n ∧ permitted rt msg a b d ∧
      result rt msg a b d sys n = rows := by
  simp only [attempt,Bind.bind,Option.bind_eq_some_iff]
  apply exists_congr
  intro n
  by_cases h : permitted rt msg a b d
  · simp only [guard,ite_eq_left h,and_iff_right h]
    simp
  · simp only [guard,h,false_and]
    simp

theorem chargeEq :
    charge rt d + d.funds.toNat = max (cost rt) d.funds.toNat := by
  unfold charge;omega

theorem returned (provisional : attempt rt msg [a,b,d,sys] = some rows) :
    commit rt msg [a,b,d,sys] =
      if charge rt d = 0 ∨ a.funds.toNat = charge rt d ∨ charge rt d + 128*rt.rate ≤ a.funds.toNat then
        some rows else none := by
  obtain ⟨n,_,permit,rfl⟩ := requested.mp provisional
  have low := permit.2.1
  have := UInt64.toNat_lt a.funds
  have rem : (UInt64.ofNat (a.funds.toNat-charge rt d)).toNat = a.funds.toNat-charge rt d := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have ok : UInt64.ofNat (a.funds.toNat-charge rt d) = a.funds ∨
      UInt64.ofNat (a.funds.toNat-charge rt d) = 0 ∨
      128*rt.rate ≤ (UInt64.ofNat (a.funds.toNat-charge rt d)).toNat ↔
      charge rt d = 0 ∨ a.funds.toNat = charge rt d ∨ charge rt d+128*rt.rate ≤ a.funds.toNat := by
    rw [← UInt64.toNat_inj,← UInt64.toNat_inj (a := UInt64.ofNat (a.funds.toNat-charge rt d)) (b := 0),
      rem,UInt64.toNat_zero]
    omega
  rw [commit,provisional]
  change (if UInt64.ofNat (a.funds.toNat-charge rt d) = a.funds ∨
      UInt64.ofNat (a.funds.toNat-charge rt d) = 0 ∨
      128*rt.rate ≤ (UInt64.ofNat (a.funds.toNat-charge rt d)).toNat then
        some (result rt msg a b d sys n) else none) = _
  split
  · rename_i h
    rw [ite_eq_left (ok.mp h)]
  · rename_i h
    rw [ite_eq_right (mt ok.mpr h)]

end Program.PrefundFeePlan
