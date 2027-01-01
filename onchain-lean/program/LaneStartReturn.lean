import LaneStartRule

namespace Program.LaneStartReturn
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartRule
open LaneEndCredit (Ledger)
open LaneEndRule (State settle)
variable {x : Capital} {q : Terms} {session shard prior seq : Nat} {l : Ledger} {y z : State}

theorem release (hit : allocate x q session shard prior seq l = some y) :
    LaneEndMoney.release y.money = some ⟨x.root,0,0,prior,seq,l⟩ := by
  obtain ⟨ok,rfl⟩ := decision.mp hit
  obtain ⟨_,_,_,_,_,_,amt,cap,_⟩ := ok
  simp [initial,LaneEndMoney.release,LaneEndMoney.ready,LaneEndMoney.credit,
    LaneEndMoney.changed,LaneEndMoney.rest,LaneEndCredit.pay,Nat.sub_add_cancel amt,cap,guard]

/-- The retirement rule needs a clear session and room to increment both
sequences a second time. A successful allocation alone grants neither. -/
theorem window (hit : allocate x q session shard prior seq l = some y) :
    settle y false = none ↔ session ≠ 0 ∨ 2^64 ≤ x.budgetSeq + 2 ∨ 2^64 ≤ x.marginSeq + 2 := by
  rw [LaneEndRule.refused,release hit]
  obtain ⟨_,rfl⟩ := decision.mp hit
  simp only [LaneEndRule.room,Bool.and_eq_false_iff,Bool.or_eq_false_iff,decide_eq_false_iff_not]
  simp [initial,LaneEndRule.withdrawable,LaneEndRule.flat]

theorem roundTrip (hit : allocate x q session shard prior seq l = some y)
    (retire : settle y false = some z) :
    z.money = ⟨x.root,0,0,prior,seq,l⟩ ∧ z.assigned = x.assigned ∧ z.children = x.children ∧
    z.active = 0 ∧ z.closed = true ∧ z.generation = 2 ∧ z.depthEpoch = 2 ∧ z.laneSeq = 2 ∧
    z.budgetSeq = x.budgetSeq+2 ∧ z.marginSeq = x.marginSeq+2 ∧
    z.budgetSeq < 2^64 ∧ z.marginSeq < 2^64 ∧ session = 0 := by
  have room := (not_congr (window hit)).mp (by simp [retire])
  obtain ⟨_,_,m,money,rfl⟩ := LaneEndRule.decision.mp retire
  rw [release hit,Option.some.injEq] at money
  subst m
  obtain ⟨_,rfl⟩ := decision.mp hit
  simp [initial,LaneEndRule.changed,LaneEndRule.returned]
  omega

end Program.LaneStartReturn
