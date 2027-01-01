import LaneEndRule

namespace Program.LaneEndEffect
open Venue Wire CashAccounts CashWire
open LaneEndRule
open LaneEndMoney (credit funded)
variable {x y z : State} {keep : Bool}

theorem claims (ok : settle x keep = some y) :
    y.trading = x.trading ∧ y.funding = x.funding ∧ y.lots = x.lots ∧
      y.basis = x.basis ∧ y.checkpoint = x.checkpoint ∧
      y.reservedCash = x.reservedCash ∧ y.orders = x.orders ∧ y.reservedBase = x.reservedBase := by
  obtain ⟨_,_,_,_,rfl⟩ := decision.mp ok
  exact ⟨rfl,rfl,rfl,rfl,rfl,rfl,rfl,rfl⟩

theorem capital (ok : settle x keep = some y) :
    funded y.money = funded x.money ∧ y.money.root = x.money.root+x.money.lane+credit x.money ∧
    y.money.lane = 0 ∧ y.money.fraction = 0 ∧
    y.money.ledger.active = x.money.ledger.active+credit x.money ∧
    y.money.ledger.settlement+credit x.money = x.money.ledger.settlement ∧
    y.money.ledger.fees = x.money.ledger.fees ∧
    LaneEndCredit.total y.money.ledger = LaneEndCredit.total x.money.ledger := by
  obtain ⟨_,_,_,paid,rfl⟩ := decision.mp ok
  obtain ⟨a,b,c,d,_,e,f,g,h⟩ := LaneEndMoney.conserved paid
  exact ⟨a,b,c,d,f,g,h,e⟩

theorem budget (ok : settle x keep = some y) :
    y.assigned + returned x = x.assigned ∧
    y.budgetSeq = x.budgetSeq + (if x.active = 1 then 1 else 0) ∧
    returned y = 0 ∧ y.assigned ≤ x.assigned := by
  have room := (checked ok).1
  obtain ⟨_,_,_,_,rfl⟩ := decision.mp ok
  have enough : returned x ≤ x.assigned := by
    unfold returned
    split
    · next active => exact (room active).1
    · exact Nat.zero_le _
  exact ⟨Nat.sub_add_cancel enough,rfl,by cases keep <;> rfl,Nat.sub_le _ _⟩

theorem claimOnly (ok : settle x true = some y) :
    y.active = 2 ∧ y.baseLimit = 0 ∧ y.closed = false ∧ y.children = x.children ∧
    y.generation = x.generation ∧ (0 < y.trading ∨ 0 < y.funding) ∧
    settle y true = none ∧ settle y false = none := by
  have pos : 0 < x.trading ∨ 0 < x.funding := by
    have h := eligible ok
    simp only [ite_true] at h
    exact h.2.2.2.2.2.2.2.2.2.2.2.2.1
  obtain ⟨_,_,_,paid,rfl⟩ := decision.mp ok
  have cleared := LaneEndMoney.conserved paid
  refine ⟨rfl,rfl,rfl,rfl,rfl,pos,refused.mpr (.inl ?_),refused.mpr (.inl ?_)⟩
  · simp [withdrawable,changed,cleared.2.2.1,cleared.2.2.2.1]
  · have no : ¬ (x.trading = 0 ∧ x.funding = 0) := by omega
    simp only [withdrawable,changed,Bool.false_eq_true,ite_false,Bool.and_eq_false_iff]
    grind

theorem close (ok : settle x false = some y) (mode : Bool) :
    y.active = 0 ∧ y.closed = true ∧ y.children+1 = x.children ∧
    y.generation = x.generation+1 ∧ y.trading = 0 ∧ y.funding = 0 ∧ settle y mode = none := by
  have count := ((checked ok).2.1 rfl).1
  have empty : x.trading = 0 ∧ x.funding = 0 := by
    have h := eligible ok
    simp only [Bool.false_eq_true,ite_false] at h
    exact h.2.2.2.2.2.2.2.2.2.2.2.2
  obtain ⟨_,_,_,_,rfl⟩ := decision.mp ok
  exact ⟨rfl,rfl,Nat.sub_add_cancel count,rfl,empty.1,empty.2,
    refused.mpr (.inl (by simp [withdrawable,changed]))⟩

/-- Later payments may make the claim-only position useful again.
They cannot return its base limit to the market a second time. -/
theorem once (prior : settle x true = some y) (same : z.active = y.active)
    {post : State} (later : settle z keep = some post) :
    post.assigned = z.assigned ∧ post.budgetSeq = z.budgetSeq := by
  have active := same.trans (claimOnly prior).1
  have b := budget later
  simpa [returned,active] using And.intro b.1 b.2.1

end Program.LaneEndEffect
