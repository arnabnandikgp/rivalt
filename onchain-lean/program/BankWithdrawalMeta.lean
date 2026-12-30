import BankWithdrawalDecision

namespace Program.BankWithdrawalMeta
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

open BankWithdrawalLayout CollectPoolLocator
variable {st out : Cross.Stage} {bal endBal : Balances}

open CollectSeries Portfolio

def identityOnly (a : Raw) : Raw := {a with data := []}

def Aligned (st out : Cross.Stage) :=
  identityOnly st.margin = identityOnly out.margin ∧ st.remaining.map identityOnly = out.remaining.map identityOnly

theorem credit (domain account : Key) (k : RiskWire.Keys) (x : Row) (y : Collection)
    (ok : Cross.credit r domain account st k x y = some out) : Aligned st out := by
  unfold Cross.credit at ok
  split at ok
  · cases ok
    exact ⟨rfl,rfl⟩
  · simp only [Option.bind_eq_bind,Option.bind_eq_some_iff,Option.pure_def] at ok
    obtain ⟨_,_,_,_,_,_,_,_,_,_,eq⟩ := ok
    cases eq
    refine ⟨rfl,?_⟩
    rw [List.map_map]
    apply List.map_congr_left
    intro a _
    simp only [Function.comp_apply]
    split <;> rfl

theorem loop (c : CashAccounts.Context) (items : List (Nat × Row × Collection))
    (ok : forIn items st (one r dir c) = some out) : Aligned st out := by
  induction items generalizing st with
  | nil =>
    change some st = some out at ok
    cases ok
    exact ⟨rfl,rfl⟩
  | cons item rest ih =>
    obtain ⟨i,x,y⟩ := item
    rw [List.forIn_cons] at ok
    cases hit : dir c.domainId x.market with
    | none => simp [one,hit] at ok
    | some k =>
      cases paid : Cross.credit r c.domain.key c.margin.key st k x y with
      | none => simp [one,hit,paid] at ok
      | some next =>
        have h := credit _ _ _ _ _ paid
        have step : one r dir c (i,x,y) st = some (.yield (project next i y)) := by
          simp [one,hit,paid]
        rw [step] at ok
        have tail := ih (st := project next i y) ok
        exact ⟨h.1.trans tail.1,h.2.trans tail.2⟩

theorem prepare (q : Input) (x : Raw) (xs : List Raw)
    (ok : Cross.prepare r dir e.clock q x xs = some (bal,out)) :
    identityOnly x = identityOnly out.margin ∧ xs.map identityOnly = out.remaining.map identityOnly := by
  rw [CollectSeries.exact] at ok
  simp only [Option.bind_eq_bind,Option.bind_eq_some_iff,Option.pure_def,Prod.exists] at ok
  obtain ⟨_,_,_,_,_,_,_,_,_,_,_,_,done,_,_,eq⟩ := ok
  cases eq
  exact loop _ _ done

end Program.BankWithdrawalMeta
