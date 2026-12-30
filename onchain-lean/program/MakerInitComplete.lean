import MakerInitIdentity

namespace Program.MakerInitComplete
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open BankTable (descriptor Table)
open BankWire (message)
open MakerWire (row)
variable {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerInitRoute (actor dstB dstP program first second finish Selected)
open MakerInitFunds (runtime)
open BankSetupMap (Service Call)
open MakerDynamic (name data)
open MakerInitBank (ixPtr pidPtr one two bill accounts cash)
open MakerInitPlan (submitted total)
open MakerInitPlace (Layout coin own op Outside)
variable (h : MakerInitBank.Context s p xs len e keys) (four : xs.length = 4)
    (sel : Selected s p xs len)
    (left : one s t p xs len bb) (right : two t u p xs len pb)

open MakerInitDecision (Effect request Allows)
variable (out : Effect s u post p xs len bb pb)
open MakerInitRead (Images)
open MakerInitProjection (prediction remainder change)
open MakerInitBinding (Registration binds agrees)


def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) : SvmStep Unit → Prop
  | .ok _ post =>
    xs.length = 4 ∧
    (∃ bb pb, request s p xs len e = some (bb,pb) ∧ Images s post p xs len e bb pb ∧
      MakerInitIdentity.Bound s post p xs len e bb pb) ∧
    prediction s p xs len e =
      if remainder s p xs e then some (change s post p xs len) else none
  | .err code post =>
    ¬Allows s p xs len e ∧ MakerInitStop.Failure s p xs len code post ∧
    OwnerReceipt.visible s (.err code post) = s ∧ prediction s p xs len e = none

/-- The bank applies its payer check after the program returns. An
event in a failed transaction does not enter the committed event list. -/
def settled (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (step : SvmStep Unit) : Option SvmState :=
  match step with
  | .err _ _ => none
  | .ok _ post => if remainder s p xs e then some post else none

include h

theorem complete : Receipt s p xs len e (MakerInit.entry p s) := by
  cases result : MakerInit.entry p s with
  | ok r post =>
    cases r
    obtain ⟨n,tag,width,bb,t,pb,u,yes,left,right,out⟩ := MakerInitDecision.commit h result
    have im := MakerInitRead.readback h n tag left right out width
    exact ⟨n,⟨bb,pb,yes,im,MakerInitIdentity.bound h n yes im⟩,MakerInitProjection.project h n yes im⟩
  | err code post =>
    have no : ¬Allows s p xs len e := by
      intro allow
      obtain ⟨v,ok⟩ := (MakerInitDecision.decision h).mp allow
      rw [result] at ok
      contradiction
    exact ⟨no,MakerInitStop.failed h.input result,rfl,MakerInitProjection.denied h no⟩

theorem committed :
    prediction s p xs len e =
      (settled s p xs e (MakerInit.entry p s)).map (fun post => change s post p xs len) := by
  have receipt := complete h
  cases result : MakerInit.entry p s with
  | ok r post =>
    rw [result,Receipt] at receipt
    rw [receipt.2.2,settled]
    split <;> rfl
  | err code post =>
    rw [result,Receipt] at receipt
    exact receipt.2.2.2

theorem accepted :
    (prediction s p xs len e).isSome = true ↔
    ∃ post, MakerInit.entry p s = .ok () post ∧
      (cash post p xs = 0 ∨ rent (runtime s e) 0 ≤ cash post p xs) := by
  have receipt := complete h
  rw [committed h]
  cases result : MakerInit.entry p s with
  | ok r post =>
    cases r
    rw [result,Receipt] at receipt
    obtain ⟨_,⟨bb,pb,_,_,bound⟩,_⟩ := receipt
    have allowed : remainder s p xs e = true ↔ _ := bound.2.2.2.2
    simp [settled,allowed]
  | err code post => simp [settled]

theorem refused :
    prediction s p xs len e = none ↔
    (∃ code post, MakerInit.entry p s = .err code post ∧
      MakerInitStop.Failure s p xs len code post ∧ OwnerReceipt.visible s (.err code post) = s) ∨
    (∃ post, MakerInit.entry p s = .ok () post ∧ 0 < cash post p xs ∧
      cash post p xs < rent (runtime s e) 0 ∧
      post.logs = (OwnerTriple.logged s [configured (row s p xs 0) (row s p xs 1)
        (message s p xs len)]).logs ∧ (settled s p xs e (.ok () post)).getD s = s) := by
  have receipt := complete h
  rw [committed h]
  cases result : MakerInit.entry p s with
  | err code post =>
    rw [result,Receipt] at receipt
    exact ⟨fun _ => .inl ⟨code,post,rfl,receipt.2.1,rfl⟩,fun _ => rfl⟩
  | ok r post =>
    cases r
    rw [result,Receipt] at receipt
    obtain ⟨_,⟨bb,pb,_,im,bound⟩,_⟩ := receipt
    have allowed : remainder s p xs e = true ↔ _ := bound.2.2.2.2
    by_cases ok : remainder s p xs e = true
    · have enough := allowed.mp ok
      simp [settled,ok]
      omega
    · have dust := mt allowed.mpr ok
      refine ⟨fun _ => .inr ⟨post,rfl,by omega,by omega,im.eventLog,?_⟩,?_⟩
      · simp [settled,ok]
      · simp [settled,ok]

end Program.MakerInitComplete
