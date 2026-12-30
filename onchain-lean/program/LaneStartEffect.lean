import LaneStartRequests

namespace Program.LaneStartEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartWire
open LaneStartHost
open ProducerRegistration (allocated rent)
open Governance (asBytes field)
variable {rt : FirmWriteRule.Runtime} {find : Find} {ix : Bytes} {a : List Raw}
  {funds : List Nat} {post : Receipt}

theorem lengths {k : Raw} (wide : k.data.length = 83)
    (m r pos book price : Raw) (pb lb : UInt8) (amount lots : Nat) :
    (positionData m k pb amount).length = 157 ∧ (laneData r k pos book price lb lots).length = 191 := by
  simp only [positionData,laneData,LaneEndWire.isoTag,FirmWriteRule.laneTag,field,asBytes,width,
    List.length_append,List.length_replicate,List.length_cons,List.length_nil,
    List.length_take,List.length_drop,wide]
  decide

theorem attemptedOutputs (ok : attempt rt find ix a funds = some post) :
    calls rt ix a funds = [(7,157),(8,191)] ∧
    funds.sum = post.balances.sum ∧ post.rows.length = 14 ∧ post.balances.length = 14 ∧
    post.rows.map (·.account.key) = a.map (·.account.key) ∧ post.events.length = 2 ∧
    post.balances[1]? = some post.remainder := by
  unfold attempt at ok
  split at ok <;> try contradiction
  split at ok <;> try contradiction
  unfold calls
  generalize requests : both rt ix _ _ = planned at ok ⊢
  cases planned with
  | none => contradiction
  | some bs =>
    rcases bs with ⟨pb,lb⟩
    simp only [guard] at ok
    split at ok <;> try contradiction
    rename_i test
    simp only [Bool.and_eq_true] at test
    have enough := test.1.1.1.1.1
    simp only [decide_eq_true_eq] at enough
    simp [Option.bind_eq_some_iff] at ok
    obtain ⟨y,_,eq⟩ := ok
    cases eq
    simp [allocated,LaneEndWire.writeBudget,LaneEndWire.writeMargin,LaneEndWire.set,logs]
    unfold cost at *
    omega

theorem settled (ok : commit rt (attempt rt find ix a funds) = some post) :
    calls rt ix a funds = [(7,157),(8,191)] ∧ funds.sum = post.balances.sum ∧
    attempted (attempt rt find ix a funds) = post.events ∧ post.events.length = 2 ∧
    (post.remainder = 0 ∨ rent rt 0 ≤ post.remainder) := by
  obtain ⟨done,floor⟩ := accepted.mp ok
  have h := attemptedOutputs done
  exact ⟨h.1,h.2.1,by rw [done];rfl,h.2.2.2.2.2.1,floor⟩

end Program.LaneStartEffect
