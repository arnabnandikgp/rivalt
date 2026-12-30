import ProducerRegistration

namespace Program.ProducerRegistrationEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerRegistration
open Governance (asBytes)
variable {rt : FirmWriteRule.Runtime} {ix : Bytes} {accounts post : List Raw}
    {funds after : List Nat}

theorem lengths (wide : 44 ≤ ix.length) (o d m p z : Raw) (mb rb : UInt8) :
    (marginData d o ix mb).length = 1698 ∧
    (registrationData d o m p z ix rb).length = 215 := by
  simp only [List.length_append,List.length_replicate,List.length_cons,List.length_nil,
    List.length_take,List.length_drop,marginData,registrationData,MakerExitRequest.marginTag,MakerExitRule.tag,
    MakerInitRule.part,asBytes,width]
  omega

theorem charge {n : Nat} (ok : funded rt n) :
    n - cost rt + rent rt 1698 + rent rt 215 = n ∧
    (n - cost rt = 0 ∨ rent rt 0 ≤ n - cost rt) := by
  have enough : cost rt ≤ n ∧ (n = cost rt ∨ cost rt + rent rt 0 ≤ n) := of_decide_eq_true ok
  unfold cost at enough
  unfold cost
  omega

theorem outputs (ok : ProducerRegistration.run rt ix accounts funds = some (post,after)) :
    attempts rt ix accounts funds = [(4,1698),(5,215)] ∧
    funds.sum = after.sum ∧ after.length = 9 ∧ post.length = 9 ∧
    (post.map (·.account.key)) = (accounts.map (·.account.key)) := by
  unfold ProducerRegistration.run at ok
  split at ok <;> try contradiction
  split at ok <;> try contradiction
  rename_i g amount c d p z s
  unfold attempts
  generalize calls : bothCalls rt ix _ _ = planned at ok ⊢
  cases planned with
  | none => contradiction
  | some bs =>
    rcases bs with ⟨mb,rb⟩
    simp [guard] at ok
    split at ok <;> try contradiction
    rename_i test
    have bal := (charge test.1.2).1
    simp at ok
    obtain ⟨rfl,rfl⟩ := ok
    simp [allocated]
    omega

end Program.ProducerRegistrationEffect
