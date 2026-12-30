import ProducerReceipt

namespace Program.ProducerComplete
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
open ProducerApproval (gateApproval verify Approved)
variable (h : Services s p len xs env addr) (many : 9 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openMargin p len xs s = .ok mb t) (b : openReg p len xs t = .ok rb u)
open ProducerLayout (marginImage registrationImage)
variable (ok : late p len xs u = .ok () v) (saved : finish p xs mb rb v = .ok () post)
open CreateBank (cost Allocated)
open ProducerRegistration (allocated firstCall bothCalls attempts funded)
open ProducerLate (Checks)
open ProducerLedger (slots balances result ledger Written)
open ProducerDecision (Plan Allows requests fees)
open ProducerProjection (prediction remainder)
variable {err : Ptr}
open ProducerReceipt (Failure Receipt)
variable (ctx : ProducerReceipt.Input s p xs len env addr)
include ctx

theorem complete : Receipt s p xs len env addr (ProducerEnroll.entry p s) := by
  by_cases many : 9 ≤ xs.length
  · by_cases tag : Select s p len xs
    · have svc := ctx.services many tag
      cases hit : ProducerEnroll.entry p s with
      | ok x post =>
        cases x
        exact ProducerReceipt.success svc many tag hit
      | err e post =>
        refine ⟨?_,ProducerReceipt.failure svc many tag hit,rfl⟩
        intro allowed
        obtain ⟨_,ok⟩ := (ProducerDecision.run svc many tag).mpr allowed
        rw [hit] at ok
        contradiction
    obtain ⟨_,no⟩ := ProducerRoute.wrong ctx.wire ctx.low many tag
    rw [no,Receipt]
    exact ⟨by rintro ⟨k,b,plan⟩;exact tag (ProducerProjection.valid plan.1).1,
      .inl ⟨.inr tag,rfl⟩,rfl⟩
  rw [ProducerRoute.small ctx.wire (by omega),Receipt]
  exact ⟨by rintro ⟨k,b,plan⟩;exact many (Nat.le_of_eq plan.2.2.2.2.1.symm),
    .inl ⟨.inl (by omega),rfl⟩,rfl⟩

def settled (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (step : SvmStep Unit) :
    Option SvmState :=
  match step with
  | .err _ _ => none
  | .ok _ post => if remainder s p xs then some post else none

theorem committed :
    prediction s p xs len env addr =
      (settled s p xs (ProducerEnroll.entry p s)).map (fun post => result s post p xs) := by
  have proof := complete ctx
  cases hit : ProducerEnroll.entry p s with
  | ok x post =>
    rw [hit,Receipt] at proof
    obtain ⟨k,b,plan,write⟩ := proof
    rw [ProducerProjection.project plan write,settled]
    split <;> rfl
  | err e post =>
    rw [hit,Receipt] at proof
    exact ProducerProjection.denied proof.1

theorem floor (hit : ProducerEnroll.entry p s = .ok () post) :
    remainder s p xs ↔ funds post (payer p xs) = 0 ∨
      128*s.rent.lamportsPerByteYear.toNat ≤ funds post (payer p xs) := by
  have proof := complete ctx
  rw [hit,Receipt] at proof
  obtain ⟨k,b,plan,write⟩ := proof
  have cash := ProducerProjection.cash write
  have fit := plan.2.1
  unfold remainder
  dsimp only
  omega

theorem accepted :
    (prediction s p xs len env addr).isSome = true ↔
      ∃ post, ProducerEnroll.entry p s = .ok () post ∧
        (funds post (payer p xs) = 0 ∨
          128*s.rent.lamportsPerByteYear.toNat ≤ funds post (payer p xs)) := by
  rw [committed ctx]
  cases hit : ProducerEnroll.entry p s with
  | ok x post =>
    cases x
    simp [settled,← floor ctx hit]
  | err e post => simp [settled]

theorem refused :
    prediction s p xs len env addr = none ↔
    (∃ e post, ProducerEnroll.entry p s = .err e post ∧ Failure s post p xs len e ∧
      OwnerReceipt.visible s (.err e post) = s) ∨
    (∃ post, ProducerEnroll.entry p s = .ok () post ∧ 0 < funds post (payer p xs) ∧
      funds post (payer p xs) < 128*s.rent.lamportsPerByteYear.toNat ∧ post.logs = s.logs ∧
      (settled s p xs (.ok () post)).getD s = s) := by
  have proof := complete ctx
  rw [committed ctx]
  cases hit : ProducerEnroll.entry p s with
  | err e post =>
    rw [hit,Receipt] at proof
    exact ⟨fun _ => .inl ⟨e,post,rfl,proof.2.1,rfl⟩,fun _ => rfl⟩
  | ok x post =>
    cases x
    rw [hit,Receipt] at proof
    obtain ⟨k,b,_,write⟩ := proof
    by_cases yes : remainder s p xs
    · have enough := (floor ctx hit).mp yes
      simp [settled,yes]
      omega
    · have dust := mt (floor ctx hit).mpr yes
      refine ⟨fun _ => .inr ⟨post,rfl,by omega,by omega,write.logs,?_⟩,?_⟩
      · simp [settled,yes]
      · simp [settled,yes]

theorem conserved (hit : ProducerEnroll.entry p s = .ok () post) :
    (balances post p xs).sum = (balances s p xs).sum ∧
    funds post (margin p xs) = cost s 1698 ∧ funds post (reg p xs) = cost s 215 ∧
    post.logs = s.logs := by
  have proof := complete ctx
  rw [hit,Receipt] at proof
  obtain ⟨k,b,plan,write⟩ := proof
  obtain ⟨_,m,r⟩ := ProducerProjection.valid plan.1
  have enough := plan.2.1
  have eq := write.money
  have left : funds post (margin p xs) = cost s 1698 :=
    Option.some.inj (congrArg (fun l : List Nat => l[4]?) eq)
  have right : funds post (reg p xs) = cost s 215 :=
    Option.some.inj (congrArg (fun l : List Nat => l[5]?) eq)
  refine ⟨?_,left,right,write.logs⟩
  rw [eq,ledger,balances,m,r]
  simp only [List.sum_cons,List.sum_nil]
  omega

end Program.ProducerComplete
