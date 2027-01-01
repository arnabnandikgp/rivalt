import BudgetOpenRule

namespace Program.BudgetOpenPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime fresh)
open AccountView (dataPtr keyPtr ownerPtr)
open Governance (asBytes field)
open CollectSequence (bind refused)
open BankWire (message)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

open BudgetOpenRule
variable {f : Fixed}

theorem proposedIff :
    proposed rt msg f = some bump ↔
    selected msg ∧ distinct f = true ∧ header rt f ∧ candidate f ∧
      rt.find (seeds f) = some (f.budget.raw.account.key,bump) := by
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
    attempt rt msg (f.list []) = some rows ↔
    ∃ n, proposed rt msg f = some n ∧ permitted rt msg f ∧
      result rt msg f n = rows := by
  simp only [Fixed.list,attempt,Bind.bind,Option.bind_eq_some_iff]
  apply exists_congr
  intro n
  by_cases h : permitted rt msg f
  · simp only [guard,ite_eq_left h,and_iff_right h]
    simp
  · simp only [guard,h,false_and]
    simp

theorem paid (pay : charge rt f ≤ f.gov.funds.toNat)
    (width : f.budget.funds.toNat + charge rt f < 2^64) :
    (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat +
      (UInt64.ofNat (f.budget.funds.toNat+charge rt f)).toNat =
    f.gov.funds.toNat + f.budget.funds.toNat := by
  have := UInt64.toNat_lt f.gov.funds
  rw [UInt64.toNat_ofNat',UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt width]
  omega

theorem returned (provisional : attempt rt msg (f.list []) = some rows) :
    commit rt msg (f.list []) =
      if charge rt f = 0 ∨ f.gov.funds.toNat = charge rt f ∨ charge rt f + 128*rt.rate ≤ f.gov.funds.toNat then
        some rows else none := by
  obtain ⟨n,_,permit,rfl⟩ := requested.mp provisional
  have low := permit.1
  have := UInt64.toNat_lt f.gov.funds
  have rem : (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat = f.gov.funds.toNat-charge rt f := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have ok : UInt64.ofNat (f.gov.funds.toNat-charge rt f) = f.gov.funds ∨
      UInt64.ofNat (f.gov.funds.toNat-charge rt f) = 0 ∨
      128*rt.rate ≤ (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat ↔
      charge rt f = 0 ∨ f.gov.funds.toNat = charge rt f ∨ charge rt f+128*rt.rate ≤ f.gov.funds.toNat := by
    simp only [← UInt64.toNat_inj,rem,UInt64.toNat_zero]
    omega
  rw [commit,provisional]
  change (if UInt64.ofNat (f.gov.funds.toNat-charge rt f) = f.gov.funds ∨
      UInt64.ofNat (f.gov.funds.toNat-charge rt f) = 0 ∨
      128*rt.rate ≤ (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat then
        some (result rt msg f n) else none) = _
  split
  · rename_i h
    rw [ite_eq_left (ok.mp h)]
  · rename_i h
    rw [ite_eq_right (mt ok.mpr h)]


theorem shape (ok : attempt rt msg rows = some out) :
    ∃ f n, rows = Fixed.list f [] ∧ proposed rt msg f = some n ∧
      permitted rt msg f ∧ result rt msg f n = out := by
  match rows with
  | [a,b,c,y,z] =>
    let f : Fixed := ⟨a,b,c,y,z⟩
    obtain ⟨n,req,ok,eq⟩ := (requested (f:=f)).mp ok
    exact ⟨f,n,rfl,req,ok,eq⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] |
    _::_::_::_::_::_::_ => simp [attempt] at ok

end Program.BudgetOpenPlan
