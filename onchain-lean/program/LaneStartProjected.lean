import LaneStartCompare

namespace Program.LaneStartProjected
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

open LaneStartCompare (candidate host)

def Refusal (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Ptr) :=
  (¬Unique xs ∨ LaneStartReceipt.Failure s post p xs len e) ∧
    OwnerReceipt.visible s (.err e post) = s

def Result (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find)
    (accounts : List Raw) (cash : List Nat) : SvmStep Unit → Prop
  | .ok _ post => Unique xs ∧ xs.length = 14 ∧
      LaneStartRun.Posted s post p len xs env addr find ∧
      ∃ x, candidate s p len xs env addr find accounts cash = some x ∧ Matches s post p xs x
  | .err e post => Refusal s post p len xs e ∧
      candidate s p len xs env addr find accounts cash = none

include ctx images funded

theorem complete :
    Result s p len xs env addr find accounts cash (LaneStart.entry p s) := by
  by_cases unique : Unique xs
  · have inp := LaneStartKeys.input ctx unique
    have proof := LaneStartBank.complete inp
    have same := LaneStartCompare.same (find:=find) (env:=env) (addr:=addr) (len:=len) images funded unique
    cases hit : LaneStart.entry p s with
    | ok x post =>
      cases x
      rw [hit,LaneStartReceipt.Receipt] at proof
      obtain ⟨y,yes,obs,count⟩ := LaneStartBank.matched inp hit
      exact ⟨unique,count,proof,y,same.trans yes,obs⟩
    | err e post =>
      rw [hit,LaneStartReceipt.Receipt] at proof
      exact ⟨⟨.inr proof.2.1,rfl⟩,same.trans (LaneStartPrediction.denied proof.1)⟩
  obtain ⟨e,post,err,rollback⟩ := LaneStartKeys.refused ctx unique
  rw [err,Result]
  exact ⟨⟨.inl unique,rollback⟩,LaneStartCompare.duplicate ctx images unique⟩

theorem committed :
    host s p len xs env addr find accounts cash = some x ↔
    candidate s p len xs env addr find accounts cash = some x ∧
    ∃ post, LaneStart.entry p s = .ok () post ∧ Matches s post p xs x ∧
      settled s p xs (.ok () post) = some post := by
  by_cases unique : Unique xs
  · rw [host,LaneStartCompare.same images funded unique]
    exact LaneStartOutcome.committed (LaneStartKeys.input ctx unique)
  rw [host,LaneStartCompare.duplicate ctx images unique]
  simp [LaneStartHost.commit]

theorem accepted :
    (host s p len xs env addr find accounts cash).isSome = true ↔
    ∃ post, LaneStart.entry p s = .ok () post ∧ floor s post p xs := by
  by_cases unique : Unique xs
  · rw [host,LaneStartCompare.same images funded unique]
    exact LaneStartBank.committed (LaneStartKeys.input ctx unique)
  obtain ⟨e,post,err,_⟩ := LaneStartKeys.refused ctx unique
  rw [host,LaneStartCompare.duplicate ctx images unique,err]
  simp [LaneStartHost.commit]

theorem refused :
    host s p len xs env addr find accounts cash = none ↔
    (∃ e post, LaneStart.entry p s = .err e post ∧ Refusal s post p len xs e ∧
      candidate s p len xs env addr find accounts cash = none) ∨
    (∃ post x, LaneStart.entry p s = .ok () post ∧
      candidate s p len xs env addr find accounts cash = some x ∧ Matches s post p xs x ∧
      0 < x.remainder ∧ x.remainder < 128*s.rent.lamportsPerByteYear.toNat ∧ x.events.length = 2 ∧
      (settled s p xs (.ok () post)).getD s = s) := by
  by_cases unique : Unique xs
  · rw [host,LaneStartCompare.same images funded unique]
    simpa only [LaneStartBank.host,Refusal,unique,not_true_eq_false,false_or,and_assoc] using
      (LaneStartOutcome.refused (LaneStartKeys.input ctx unique))
  obtain ⟨e,post,err,rollback⟩ := LaneStartKeys.refused ctx unique
  have no := LaneStartCompare.duplicate (cash:=cash) ctx images unique
  exact ⟨fun _ => .inl ⟨e,post,err,⟨.inl unique,rollback⟩,no⟩,fun _ => by rw [host,no];rfl⟩

theorem conserved (hit : LaneStart.entry p s = .ok () post) :
    (balances post p xs).sum = cash.sum ∧
    funds post (position p xs) = CreateBank.cost s 157 ∧ funds post (lane p xs) = CreateBank.cost s 191 ∧
    ∃ events : List Bytes, events.length = 2 ∧ post.logs = (OwnerTriple.logged s events).logs := by
  have proof := complete ctx images funded
  rw [hit,Result] at proof
  rw [funded proof.2.1]
  exact LaneStartOutcome.conserved (LaneStartKeys.input ctx proof.1) hit

end Program.LaneStartProjected
