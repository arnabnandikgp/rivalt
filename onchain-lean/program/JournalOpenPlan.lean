import JournalOpenRule

namespace Program.JournalOpenPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}

theorem askedIff :
    asked rt msg f = some bump ↔
    selected msg ∧ distinct f = true ∧ header rt f ∧ reachable f ∧
      rt.find (seeds f) = some (f.journal.raw.account.key,bump) := by
  simp only [asked,Bind.bind,Option.bind_eq_some_iff,guard]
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

theorem proposedIff :
    proposed rt msg f = some bump ↔
    selected msg ∧ distinct f = true ∧ header rt f ∧
    (f.journal.raw.account.writable = true ∧ vacant f) ∧
      rt.find (seeds f) = some (f.journal.raw.account.key,bump) := by
  by_cases good : vacant f
  · rw [proposed,ite_eq_left good,askedIff,reachable]
    grind
  · rw [proposed,ite_eq_right good]
    grind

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
    (fits : charge rt f + f.journal.funds.toNat < 2^64) :
    (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat +
      (UInt64.ofNat (charge rt f+f.journal.funds.toNat)).toNat =
    f.gov.funds.toNat+f.journal.funds.toNat := by
  have := UInt64.toNat_lt f.gov.funds
  rw [UInt64.toNat_ofNat',UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),
    Nat.mod_eq_of_lt fits]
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
  have ok : (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat = f.gov.funds.toNat ∨
      (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat = 0 ∨
      128*rt.rate ≤ (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat ↔
      charge rt f = 0 ∨ f.gov.funds.toNat = charge rt f ∨ charge rt f+128*rt.rate ≤ f.gov.funds.toNat := by
    rw [rem]
    omega
  rw [commit,provisional]
  change (if (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat = f.gov.funds.toNat ∨
      (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat = 0 ∨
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
  | [a,b,c,d,e,y,z] =>
    let f : Fixed := ⟨a,b,c,d,e,y,z⟩
    obtain ⟨n,req,ok,eq⟩ := (requested (f:=f)).mp ok
    exact ⟨f,n,rfl,req,ok,eq⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] |
    _::_::_::_::_::_::_::_::_ => simp [attempt] at ok

end Program.JournalOpenPlan
