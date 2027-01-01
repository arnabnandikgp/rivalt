import ProducerKeys

namespace Program.ProducerProjected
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
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)
open ProducerOriginal (Early)
open ProducerLedger (slots balances result)
open ProducerProjection (prediction remainder)
open ProducerComplete (settled)
open BankOriginal (Unique)
variable {accounts : List Raw} {cash : List Nat}
open ProducerKeys (Context)
variable (ctx : Context s p len xs env addr keys)
    (images : LaneEndProjected.Matches s p xs keys accounts)
    (funded : xs.length = 9 → cash = balances s p xs)

abbrev host (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (accounts : List Raw) (cash : List Nat) :=
  ProducerAliases.result (runtime s env addr) (message s p xs len) accounts cash

def Refusal (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Ptr) :=
  (¬Unique xs ∨ ProducerReceipt.Failure s post p xs len e) ∧
    OwnerReceipt.visible s (.err e post) = s

def Result (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (accounts : List Raw)
    (cash : List Nat) : SvmStep Unit → Prop
  | .ok _ post => Unique xs ∧ xs.length = 9 ∧
      ProducerReceipt.Receipt s p xs len env addr (.ok () post) ∧
      host s p len xs env addr accounts cash =
        if remainder s p xs then some (result s post p xs) else none
  | .err e post => Refusal s post p len xs e ∧ host s p len xs env addr accounts cash = none

include ctx images funded

theorem complete : Result s p len xs env addr accounts cash (ProducerEnroll.entry p s) := by
  by_cases unique : Unique xs
  · have inp := ProducerKeys.input ctx unique
    have proof := ProducerComplete.complete inp
    have same := ProducerKeys.same ctx images unique funded
    cases hit : ProducerEnroll.entry p s with
    | ok x post =>
      rw [hit,ProducerReceipt.Receipt] at proof
      obtain ⟨m,r,plan,write⟩ := proof
      exact ⟨unique,plan.2.2.2.2.1,⟨m,r,plan,write⟩,same.trans (ProducerProjection.project plan write)⟩
    | err e post =>
      rw [hit,ProducerReceipt.Receipt] at proof
      exact ⟨⟨.inr proof.2.1,rfl⟩,same.trans (ProducerProjection.denied proof.1)⟩
  obtain ⟨e,post,err,rollback⟩ := ProducerKeys.refused ctx unique
  rw [err,Result]
  exact ⟨⟨.inl unique,rollback⟩,ProducerAliases.duplicate (mt (ProducerKeys.names ctx images).mp unique)⟩

theorem committed :
    host s p len xs env addr accounts cash =
      (settled s p xs (ProducerEnroll.entry p s)).map (fun post => result s post p xs) := by
  have proof := complete ctx images funded
  cases hit : ProducerEnroll.entry p s with
  | ok x post =>
    rw [hit,Result] at proof
    rw [proof.2.2.2,settled]
    split <;> rfl
  | err e post =>
    rw [hit,Result] at proof
    exact proof.2

theorem accepted :
    (host s p len xs env addr accounts cash).isSome = true ↔
      ∃ post, ProducerEnroll.entry p s = .ok () post ∧
        (funds post (payer p xs) = 0 ∨
          128*s.rent.lamportsPerByteYear.toNat ≤ funds post (payer p xs)) := by
  by_cases unique : Unique xs
  · rw [host,ProducerKeys.same ctx images unique funded]
    exact ProducerComplete.accepted (ProducerKeys.input ctx unique)
  obtain ⟨e,post,err,_⟩ := ProducerKeys.refused ctx unique
  simp [committed ctx images funded,err,settled]

theorem refused :
    host s p len xs env addr accounts cash = none ↔
      (∃ e post, ProducerEnroll.entry p s = .err e post ∧ Refusal s post p len xs e) ∨
      (∃ post, ProducerEnroll.entry p s = .ok () post ∧ 0 < funds post (payer p xs) ∧
        funds post (payer p xs) < 128*s.rent.lamportsPerByteYear.toNat ∧ post.logs = s.logs ∧
        (settled s p xs (.ok () post)).getD s = s) := by
  by_cases unique : Unique xs
  · rw [host,ProducerKeys.same ctx images unique funded]
    simpa [Refusal,unique] using ProducerComplete.refused (ProducerKeys.input ctx unique)
  obtain ⟨e,post,err,rollback⟩ := ProducerKeys.refused ctx unique
  rw [committed ctx images funded,err]
  exact ⟨fun _ => .inl ⟨e,post,rfl,.inl unique,rollback⟩,fun _ => rfl⟩

theorem conservation {after : List Raw} {money : List Nat}
    (ok : host s p len xs env addr accounts cash = some (after,money)) :
    cash.sum = money.sum ∧ accounts.map (·.account.key) = after.map (·.account.key) := by
  have yes : (host s p len xs env addr accounts cash).isSome := by rw [ok];rfl
  obtain ⟨post,hit,_⟩ := (accepted ctx images funded).mp yes
  rw [host,ProducerAliases.unique ((ProducerKeys.names ctx images).mpr
    (ProducerKeys.original ctx hit))] at ok
  have effect := ProducerRegistrationEffect.outputs ok
  exact ⟨effect.2.1,effect.2.2.2.2.symm⟩

end Program.ProducerProjected
