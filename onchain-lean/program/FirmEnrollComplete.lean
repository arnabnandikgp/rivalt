import FirmEnrollCalls

namespace Program.FirmEnrollComplete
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
open FirmEnrollProjection (prediction remainder change project denied cash)
open FirmEnrollDecision (complete)

def settled (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (step : SvmStep Unit) :
    Option SvmState :=
  match step with
  | .err _ _ => none
  | .ok _ post => if remainder s p xs then some post else none

include h

theorem receipt : Receipt s p xs len env addr (FirmEnroll.entry p s) := complete h

theorem committed :
    prediction s p xs len env addr =
      (settled s p xs (FirmEnroll.entry p s)).map (fun post => change s post p xs) := by
  have proof := complete h
  cases hit : FirmEnroll.entry p s with
  | ok x post =>
    rw [hit,Receipt] at proof
    obtain ⟨k,out,done⟩ := proof
    rw [project done,settled]
    split <;> rfl
  | err code post =>
    rw [hit,Receipt] at proof
    exact denied proof.1

theorem accepted :
    (prediction s p xs len env addr).isSome = true ↔
      ∃ post, FirmEnroll.entry p s = .ok () post ∧
        (funds post (payer p xs) = 0 ∨
          128*s.rent.lamportsPerByteYear.toNat ≤ funds post (payer p xs)) := by
  have proof := complete h
  rw [committed h]
  cases hit : FirmEnroll.entry p s with
  | ok x post =>
    cases x
    rw [hit,Receipt] at proof
    obtain ⟨k,out,done⟩ := proof
    simp [settled,cash done]
  | err code post => simp [settled]

theorem refused :
    prediction s p xs len env addr = none ↔
    (∃ code post, FirmEnroll.entry p s = .err code post ∧ Failure s post p xs len code ∧
      OwnerReceipt.visible s (.err code post) = s) ∨
    (∃ post, FirmEnroll.entry p s = .ok () post ∧ 0 < funds post (payer p xs) ∧
      funds post (payer p xs) < 128*s.rent.lamportsPerByteYear.toNat ∧ post.logs = s.logs ∧
      (settled s p xs (.ok () post)).getD s = s) := by
  have proof := complete h
  rw [committed h]
  cases hit : FirmEnroll.entry p s with
  | err code post =>
    rw [hit,Receipt] at proof
    exact ⟨fun _ => .inl ⟨code,post,rfl,proof.2.1,rfl⟩,fun _ => rfl⟩
  | ok x post =>
    cases x
    rw [hit,Receipt] at proof
    obtain ⟨k,out,done⟩ := proof
    by_cases yes : remainder s p xs = true
    · have enough := (cash done).mp yes
      simp [settled,yes]
      omega
    · have dust := mt (cash done).mpr yes
      refine ⟨fun _ => .inr ⟨post,rfl,by omega,by omega,done.output.quiet,?_⟩,?_⟩
      · simp [settled,yes]
      · simp [settled,yes]

theorem conserved (hit : FirmEnroll.entry p s = .ok () post) :
    (balances post p xs).sum = (balances s p xs).sum ∧
    funds post (dest p xs) = FirmWriteRule.rent (rt s env addr) ∧
    row post p xs 4 = row s p xs 4 ∧
    word (readBook s post p xs) 122 = word (row s p xs 4) 158 := by
  have proof := complete h
  rw [hit,Receipt] at proof
  obtain ⟨k,out,done⟩ := proof
  have n := done.plan.1
  have paid := done.plan.2.2.2.1
  unfold Budget at paid
  have zero := ((prepare h (by omega)).mp done.plan.2.2.1).2.1
  have eq := done.output.fundsEq
  have fee : funds post (dest p xs) = cost s 1750 :=
    Option.some.inj (congrArg (fun l : List Nat => l[5]?) eq)
  refine ⟨?_,fee.trans (price s env addr),?_,by rw [done.output.record];exact done.effect.epoch⟩
  · rw [eq,ledger,balances,balance h (by omega),zero]
    simp only [List.sum_cons,List.sum_nil,show (0:Ptr).toNat = 0 by rfl]
    omega
  · have im := (retained (table h) (by omega) (i := 4) (by omega) (by decide) (by decide)
      done.output.scope).1
    have back := BankWire.readback _ _ _ im.bytes
    rw [row,BankTable.size] at back
    exact congrArg (fun bytes => {row s p xs 4 with data := bytes}) back

end Program.FirmEnrollComplete
