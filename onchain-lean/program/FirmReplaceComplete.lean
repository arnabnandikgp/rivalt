import FirmReplaceOutcome

namespace Program.FirmReplaceComplete
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmReplaceRoute
open FirmWriteRule (records registered publish)
open FirmReplaceBank
variable (h : Context s p xs len e keys)
open FirmReplaceAccess FirmReplaceInput
open FirmReplaceReadback (Accept Output rows)
open FirmReplaceOutcome (Denied outcome)

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : FirmRule.Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post => Accept s p xs len e keys ∧ Output s post p xs len e
  | .err c post => ¬Accept s p xs len e keys ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (.err c post) = s

include h

theorem complete : Receipt s p xs len e keys (FirmPublish.entry p s) := by
  rcases outcome h with ⟨yes,t,ok,out⟩ | ⟨no,c,t,err,quiet,_⟩
  · rw [ok];exact ⟨yes,out⟩
  · rw [err];exact ⟨no,quiet,rfl⟩

theorem accepted : Accept s p xs len e keys ↔
    ∃ post, FirmPublish.entry p s = .ok () post ∧ Output s post p xs len e := by
  constructor
  · intro yes
    exact ((outcome h).resolve_right (fun no => no.1 yes)).2
  · rintro ⟨_,ok,_⟩
    have proof := complete h
    rw [ok,Receipt] at proof
    exact proof.1

theorem refused : ¬Accept s p xs len e keys ↔ Denied s p := by
  constructor
  · intro no
    exact ((outcome h).resolve_left (fun good => no good.1)).2
  · rintro ⟨_,_,err,_⟩
    have proof := complete h
    rw [err,Receipt] at proof
    exact proof.1

theorem stale (ok : FirmPublish.entry p s = .ok () post) (env : FirmRule.Env)
    (newDepth : Ptr) :
    FirmReplace.replace env (row post p xs 3) (body s p xs len)
      (expected s p xs len) newDepth = none := by
  have proof := complete h
  rw [ok,Receipt] at proof
  have orig := proof.1.2.2.2.2
  have counter := proof.2.2.2.2.1.counter
  cases old : FirmReplaceReadback.result s p xs len e with
  | none => exact (orig old).elim
  | some out =>
    obtain ⟨_,_,_,_,pre,_⟩ := FirmReplace.decision.mp old
    cases new : FirmReplace.replace env (row post p xs 3) (body s p xs len)
        (expected s p xs len) newDepth with
    | none => rfl
    | some next =>
      obtain ⟨_,_,_,_,after,_⟩ := FirmReplace.decision.mp new
      simp only [FirmReplace.allowed,Bool.and_eq_true,beq_iff_eq] at pre after
      rw [pre.1.1.1.1.1.1,after.1.1.1.1.1.1] at counter
      omega

end Program.FirmReplaceComplete
