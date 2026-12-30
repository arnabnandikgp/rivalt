import FirmEnrollDecision

namespace Program.FirmEnrollProjection
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmEnrollPay FirmEnrollOpen
variable {addr : List Bytes → Option Key}
open FirmEnrollBank
variable (h : Context s p xs len env addr keys) (many : 7 ≤ xs.length)
  (tag : Select s p len xs)
open FirmEnrollFront
open FirmEnrollRequest
open BankSetupMap (Call Outside)
variable {i : Nat}
open FirmEnrollScope FirmEnrollStart
variable (opened : allocating s t p xs len bump)
    (initial : Blank s t u p xs len (rt s env addr).env bump)
    (pre : Front s p xs (rt s env addr).env)
open FirmEnrollAccess
open FirmEnrollInput
open FirmEnrollLedger FirmEnrollPlan
open FirmWriteRule (enroll rent enrollTag)

def observedRows (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4,
    readBook s post p xs,row s p xs 6]

def change (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  (observedRows s post p xs,balances post p xs)

abbrev remainder (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  let amount := funds s (payer p xs)
  amount == cost s 1750 || cost s 1750 + 128*s.rent.lamportsPerByteYear.toNat ≤ amount

def prediction (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) :=
  if xs.length = 7 then
    enroll (rt s env addr) (message s p xs len) (acct s p xs) (balances s p xs)
  else none

theorem select (tag : (message s p xs len).take 8 = enrollTag) : Select s p len xs := by
  refine ⟨?_,tag⟩
  have bound := congrArg List.length tag
  rw [List.length_take,message,BankWire.length,show enrollTag.length = 8 by rfl] at bound
  omega

theorem project (success : Success s post p xs len env addr bump out) :
    prediction s p xs len env addr =
      if remainder s p xs then some (change s post p xs) else none := by
  obtain ⟨⟨n,tag,req,fundsOK,roles⟩,done,_,bank⟩ := success
  have zero : funds s (dest p xs) = 0 := by
    unfold request balances FirmWriteRule.prepare at req
    cases eq : funds s (dest p xs) with
    | zero => rfl
    | succ => rw [eq] at req;contradiction
  rw [prediction,ite_eq_left n]
  unfold request balances at req
  rw [zero] at req
  unfold balances
  rw [zero,change,observedRows,bank.record,bank.fundsEq]
  unfold Roles at roles
  unfold result proto body depth at done
  unfold Budget at fundsOK
  have yes := roles.1
  have ok := roles.2
  unfold acct at req ⊢
  have reduce {α : Type} (f : UInt8 → Option α) : (some bump >>= f) = f bump := rfl
  simp only [enroll,req,reduce,tag.2,beq_self_eq_true,yes,ok,fundsOK,decide_true,
    Bool.true_and,← price,done]
  change (do
      guard (remainder s p xs)
      let new ← some out
      pure ([row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4,new,row s p xs 6],
        ledger s p xs)) = _
  cases r : remainder s p xs <;> rfl

theorem denied (no : ¬Allows s p xs len env addr) :
    prediction s p xs len env addr = none := by
  by_cases n : xs.length = 7
  · rw [prediction,ite_eq_left n]
    cases z : funds s (dest p xs) with
    | succ =>
      unfold balances
      rw [z]
      rfl
    | zero =>
      have eq : FirmWriteRule.prepare (rt s env addr) (acct s p xs)
          [funds s (accPtr p xs 0),funds s (payer p xs),funds s (accPtr p xs 2),
           funds s (accPtr p xs 3),funds s (lane p xs),0,funds s (system p xs)] =
          request s p xs env addr := by
        unfold request balances
        rw [z]
      unfold balances
      rw [z]
      unfold acct at eq ⊢
      cases hit : enroll (rt s env addr) _ _ _ with
      | none => rfl
      | some pair =>
        simp only [enroll,eq] at hit
        simp [guard,Option.bind_eq_some_iff] at hit
        obtain ⟨k,req,conditions,out,done,_⟩ := hit
        obtain ⟨sel,perm,reg,paid,_⟩ := conditions
        rw [← price] at paid
        exact (no ⟨k,out,⟨n,select sel,req,paid,perm,reg⟩,done⟩).elim
  rw [prediction,ite_eq_right n]

theorem cash (success : Success s post p xs len env addr bump out) :
    remainder s p xs = true ↔ funds post (payer p xs) = 0 ∨
      128*s.rent.lamportsPerByteYear.toNat ≤ funds post (payer p xs) := by
  have paid := success.plan.2.2.2.1
  unfold Budget at paid
  have eq : funds post (payer p xs) = funds s (payer p xs)-cost s 1750 :=
    Option.some.inj (congrArg (fun l : List Nat => l[1]?) success.output.fundsEq)
  simp only [remainder,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq,eq]
  omega

end Program.FirmEnrollProjection
