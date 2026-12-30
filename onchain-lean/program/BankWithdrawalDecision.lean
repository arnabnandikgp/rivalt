import BankWithdrawalFlat
import BankWitnessFailure

namespace Program.BankWithdrawalDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
variable {seen : Ptr} {q : UInt8}

open BankWithdrawalTable BankWithdrawalServices BankWithdrawalTerms
variable {e : Governance.Env} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}

/- Fixed bank services. Only the occupied, alias-free path needs the
market directory, typed witnesses and collection responses. -/
structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys)
    : Prop extends Profile s p xs len e.runtime keys true where
  first : BankCashAliases.First xs keys
  flat : Clear (dataRows s p xs).m → Contract s p xs len e.runtime keys true
  book : ¬ Clear (dataRows s p xs).m → BankOriginal.Unique xs →
    Services s p xs len e keys dir map

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :=
  (Clear (dataRows s p xs).m ∧ BankCashTerms.Request s p xs len e.runtime keys true) ∨
  (¬ Clear (dataRows s p xs).m ∧ BankAlias.Distinct keys xs.length ∧
    BankWithdrawalTerms.Request s p xs len e dir map)

def Failure (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys)
    (code : Ptr) (post : SvmState) :=
  (Clear (dataRows s p xs).m ∧ BankWithdrawalFlat.Failure s p xs len code post) ∨
  (¬ Clear (dataRows s p xs).m ∧
    ((¬ BankAlias.Distinct keys xs.length ∧ BankWitnessFailure.Failure s p xs len keys code post) ∨
     (BankAlias.Distinct keys xs.length ∧ BankWithdrawalRefusal.Failure s p xs len e dir map code post)))

variable (c : Context s p xs len e keys dir map)
include c

theorem occupied (busy : ¬ Clear (dataRows s p xs).m) (distinct : BankAlias.Distinct keys xs.length) :
    Services s p xs len e keys dir map :=
  c.book busy ((BankAlias.distinct c.canonical).mpr distinct)

theorem decision : GovernProof.Success (CashSigned.entry p s) ↔ Request s p xs len e keys dir map := by
  constructor
  · rintro ⟨z,ok⟩
    by_cases flat : Clear (dataRows s p xs).m
    · exact .inl ⟨flat,(BankWithdrawalFlat.committed (c.flat flat) flat ok).1⟩
    have uniq := BankWitnessOriginal.required c.toProfile c.first flat ok
    exact .inr ⟨flat,uniq,(BankWithdrawalOccupied.decision (occupied c flat uniq) flat).mp ⟨z,ok⟩⟩
  · rintro (⟨flat,yes⟩|⟨busy,uniq,yes⟩)
    · exact (BankWithdrawalFlat.decision (c.flat flat) flat).mpr yes
    · exact (BankWithdrawalOccupied.decision (occupied c busy uniq) busy).mpr yes

theorem failed (err : CashSigned.entry p s = .err code post) :
    Failure s p xs len e keys dir map code post := by
  by_cases flat : Clear (dataRows s p xs).m
  · exact .inl ⟨flat,BankWithdrawalFlat.failed (c.flat flat) flat err⟩
  refine .inr ⟨flat,?_⟩
  by_cases distinct : BankAlias.Distinct keys xs.length
  · exact .inr ⟨distinct,BankWithdrawalRefusal.failed (occupied c flat distinct) flat err⟩
  exact .inl ⟨distinct,BankWitnessFailure.failed c.toProfile c.first flat distinct err⟩

theorem refused : (¬ Request s p xs len e keys dir map) ↔
    ∃ code post, CashSigned.entry p s = .err code post ∧ Failure s p xs len e keys dir map code post ∧
      OwnerReceipt.visible s (CashSigned.entry p s) = s := by
  rw [← decision c]
  constructor
  · intro no
    obtain ⟨code,post,err,rollback⟩ := BankShape.rollback (s := s) no
    exact ⟨code,post,err,failed c err,rollback⟩
  · rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
    rw [err] at ok
    contradiction

end Program.BankWithdrawalDecision
