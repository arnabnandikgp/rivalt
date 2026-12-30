import LaneCashPreSite

namespace Program.LaneCashExternal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts terms)
open Governance (Env)
open BankWire (message)
open LaneCashSerial (fixedRows)
open LaneCashSerialInput (data)
open BankWithdrawalIndex (assigned)
open BankWithdrawalTable (tailRows)
open LaneCashLiveDirectory (Assigned)
open LaneCashPageRule (Envelope)
open LaneCashIdle (inactive)
open LaneCashOldVisit (Response Reached)
open LaneCashPageTrace (Range)
open LaneCashPlan (Plan journal)
open LaneCashDestination (licensed location)
open LaneCashDirection (takeStep)
open LaneCashSample (amountWord)
variable {s t u z w : SvmState} {rt : LaneCashHost.Runtime} {p len ctx ip r m : Ptr}
    {xs : List SerializedAccSpec} {ac : Accounts} {env : Env} {k : Key} {rs : List Raw}
    {supply : RiskWire.Keys} {amount layout lp budget : Ptr} {plan : Plan}

structure Source (z : SvmState) (ctx ip r layout : Ptr) (ac : Accounts) (env : Env)
    (rs : List Raw) : Prop where
  envelope : Envelope env ac rs
  call : ∀ w t, Reached z w t ctx ip r layout ac →
    ∃ k, Response (TickOldCell.saved t ctx r) ctx r (ctx+240) env ac (LaneCashPriorImage.loc ac) k ∧
      Range z rs k

structure Withdrawal (t : SvmState) (ctx m ip lp budget amount : Ptr) (ac : Accounts)
    (env : Env) (rs : List Raw) : Prop where
  lookup : ∃ supply, LaneCashOracle.Derived env ac supply ∧
    CollectSequence.Addresses t ctx (ip+53) supply ∧ LaneCashSnapshot.Canonical rs supply
  posting : LaneCashServices.Calls t ctx m ip lp budget amount env ac

structure Destination (t : SvmState) (ctx ip r layout : Ptr) (ac : Accounts)
    (env : Env) (rs : List Raw) (plan : Plan) : Prop where
  assigned : Assigned env ac rs
  call : licensed ac = true → ∀ u,
    TickAfter.make ctx ip (t.readU64 (ip+45)) (t.readU64 (layout+46)) t = .ok () u →
      ∃ dest, Response u ctx r (ctx+328) env ac (location ac plan) dest ∧
        Range u (journal plan rs) dest

structure External (s z : SvmState) (p len ctx : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) : Prop where
  source : ¬ inactive (fixedRows s p xs) →
    Source z ctx (data p xs 5) (data p xs 8) (data p xs 7)
      (fixedRows s p xs) rt.venue (tailRows s p xs)
  withdrawal : ∀ t,
    LaneCashRisk.previous ctx (data p xs 5) (data p xs 8) (data p xs 7) z = .ok () t →
    (terms (message s p xs len)).into = false →
    Withdrawal t ctx (data p xs 3) (data p xs 5) (data p xs 4) (data p xs 6)
      (amountWord (message s p xs len)) (fixedRows s p xs) rt.venue (tailRows s p xs)
  destination : ∀ t, LaneCashRisk.previous ctx (data p xs 5) (data p xs 8) (data p xs 7) z = .ok () t →
    ¬ inactive (fixedRows s p xs) → ∀ plan u,
    LaneCashPlan.plan rt.venue (fixedRows s p xs) (tailRows s p xs) (terms (message s p xs len)) =
      some plan →
    takeStep ctx (data p xs 3) (data p xs 5) (data p xs 4) (data p xs 6) (data p xs 8)
      (amountWord (message s p xs len)) (terms (message s p xs len)).into t = .ok () u →
    Destination u ctx (data p xs 5) (data p xs 8) (data p xs 7) (fixedRows s p xs)
      rt.venue (tailRows s p xs) plan

end Program.LaneCashExternal
