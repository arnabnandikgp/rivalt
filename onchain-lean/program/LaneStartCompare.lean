import LaneStartKeys

namespace Program.LaneStartCompare
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartScope (Scope Away later together)
open MakerDynamic (data name)
open LaneStartWire (Find)
variable (wire : BankObserved.Input s p xs len) (many : 14 ≤ xs.length)
open LaneStartKeys (Context)
open LaneStartBank (Matches floor settled)
open BankOriginal (Unique)
open LaneStartLedger (balances)
variable {accounts : List Raw} {cash : List Nat} {find : Find} {x : LaneStartHost.Receipt}
    (ctx : Context s p len xs env addr keys find)
    (images : LaneEndProjected.Matches s p xs keys accounts)
    (funded : xs.length = 14 → cash = balances s p xs)

theorem distinct {rt : FirmWriteRule.Runtime} {msg : Bytes}
    (hit : LaneStartHost.attempt rt find msg accounts cash = some x) :
    (accounts.map (·.account.key)).Nodup := by
  unfold LaneStartHost.attempt at hit
  split at hit <;> try contradiction
  split at hit <;> try contradiction
  generalize req : LaneStartHost.both rt msg _ _ = call at hit
  cases call with
  | none => contradiction
  | some bs =>
    rcases bs with ⟨pb,lb⟩
    simp only [guard] at hit
    split at hit <;> try contradiction
    rename_i test
    simp only [Bool.and_eq_true,decide_eq_true_eq] at test
    subst_vars
    exact test.1.1.1.1.2

abbrev candidate (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find)
    (accounts : List Raw) (cash : List Nat) :=
  LaneStartHost.attempt (runtime s env addr) find (message s p xs len) accounts cash

abbrev host (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find)
    (accounts : List Raw) (cash : List Nat) :=
  LaneStartHost.commit (runtime s env addr) (candidate s p len xs env addr find accounts cash)

include ctx images

theorem duplicate (no : ¬ Unique xs) :
    candidate s p len xs env addr find accounts cash = none := by
  cases hit : candidate s p len xs env addr find accounts cash with
  | none => rfl
  | some x => exact False.elim (no ((LaneStartKeys.names ctx images).mp (distinct hit)))

include funded

omit ctx in
theorem same (unique : Unique xs) :
    candidate s p len xs env addr find accounts cash =
      LaneStartPrediction.attempt s p len xs env addr find := by
  rw [candidate,LaneStartPrediction.attempt]
  split
  · rename_i count
    rw [images.original unique,BankTable.records,count,funded count]
    rfl
  · rename_i no
    have lenEq : accounts.length = xs.length := by rw [images.original unique,BankTable.count]
    unfold LaneStartHost.attempt
    split
    · simp at lenEq
      omega
    · rfl

end Program.LaneStartCompare
