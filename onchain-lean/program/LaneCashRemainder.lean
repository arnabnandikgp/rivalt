import LaneCashOldPage

namespace Program.LaneCashRemainder
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open TickDelta (Limits leave)
open TickCellGuard (direction)
open TickPost (FitsCell)
variable {v : SvmState} {q : Ptr} {g : Nat} {c d : Venue.Tick.Cell} {x : Venue.Tick.Member}

def valid (c : Venue.Tick.Cell) (q : Int) :=
  Venue.Tick.consistent c = true ∧ direction c q ∧ Venue.Tick.envelope c = true

theorem side (ok : valid c x.q) (nz : c.count ≠ 0) (live : x.q ≠ 0) : c.q.sign = x.q.sign := by
  have dir := ok.2.1 nz
  have consistent := ok.1
  simp [Venue.Tick.consistent,nz] at consistent
  by_cases neg : c.q < 0
  · rw [Int.sign_eq_neg_one_of_neg neg,Int.sign_eq_neg_one_of_neg (dir.mp neg)]
  · rw [Int.sign_eq_one_of_pos (show 0 < c.q by omega),Int.sign_eq_one_of_pos (show 0 < x.q by omega)]

theorem decision (v : TickInspect.valid c x.q) (h : Limits x) (pos : 0 < c.count)
    (gen : c.generation = g) :
    Venue.Tick.remove c x g = some d ↔
      x.cash ≤ c.cash ∧ valid (leave c x) x.q ∧ d = leave c x := by
  have same := TickDelta.side v (by omega) h.live
  constructor
  · intro op
    simp [Venue.Tick.remove,guard,Option.bind_eq_some_iff] at op
    obtain ⟨⟨_,_,_,_,_,_,_,cash⟩,⟨post,dir,lim⟩,rfl⟩ := op
    refine ⟨cash,⟨post,?_,lim⟩,rfl⟩
    intro ne
    have sign : (leave c x).q.sign = x.q.sign := (dir.resolve_left ne).trans same
    rw [← Int.sign_eq_neg_one_iff_neg,sign,Int.sign_eq_neg_one_iff_neg]
  · rintro ⟨cash,post,rfl⟩
    have dir : (leave c x).count = 0 ∨ (leave c x).q.sign = c.q.sign := by
      by_cases z : (leave c x).count = 0
      · exact .inl z
      · exact .inr ((side post z h.live).trans same.symm)
    simp [Venue.Tick.remove,guard,Option.bind_eq_some_iff]
    exact ⟨⟨v.1,v.2.2.1,pos,gen,h.live,same,h.funds.1,cash⟩,⟨post.1,dir,post.2.2⟩,rfl⟩

theorem fits (v : TickInspect.valid c x.q) (h : Limits x) (cash : x.cash ≤ c.cash) :
    FitsCell (leave c x) := by
  have bounds := TickRemainder.bounded v h
  have money := v.2.2.1
  simp only [Venue.Tick.backed,Bool.and_eq_true,decide_eq_true_eq,Portfolio.unit] at money
  have hold := h.funds
  refine ⟨bounds.2.2.2.2.1,bounds.2.2.2.2.2.1,?_⟩
  change 0 ≤ c.cash-x.cash ∧ c.cash-x.cash < 2^128
  omega

end Program.LaneCashRemainder
