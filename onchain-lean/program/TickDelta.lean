import TickPriorReceipt

namespace Program.TickDelta
open LeanSVM Venue Venue.Tick TickInspect TickCellGuard

/-! Isolate the checks the page routine repeats on both sides of
the transition. A fractional balance cannot cover a whole-atom debit. -/
structure Limits (x : Member) : Prop where
  live : x.q ≠ 0
  size : x.q.natAbs ≤ 10^8
  weight : x.weight.natAbs ≤ 7*10^32
  funds : 0 ≤ x.cash ∧ x.cash ≤ 10^27

def leave (c : Cell) (x : Member) : Cell :=
  ⟨⟨c.q-x.q,c.weight-x.weight,c.cash-x.cash⟩,
    c.count-1,c.generation,c.whole-x.cash/Portfolio.unit⟩

def join (c : Cell) (x : Member) (stay : Bool) : Cell :=
  let gen := if c.count = 0 ∧ stay = false then c.generation+1 else c.generation
  ⟨⟨c.q+x.q,c.weight+x.weight,c.cash+x.cash⟩,
    c.count+1,gen,c.whole+x.cash/Portfolio.unit⟩

variable {c d : Cell} {x : Member} {g cap : Nat} {stay : Bool}

theorem bounds {leg : Rivalt.Risk.Leg} {cash fraction : Ptr}
    (live : leg.q ≠ 0) (qty : leg.q.natAbs ≤ 10^8) (small : TickMemberWeight.small leg)
    (ok : TickMemberFunds.allowed cash fraction) :
    Limits (TickMemberWeight.member leg cash fraction) ∧
      (TickMemberWeight.member leg cash fraction).cash/Portfolio.unit = cash.toNat := by
  obtain ⟨_,_,_,_⟩ := small
  obtain ⟨frac,total⟩ := ok
  unfold TickMemberFunds.funds at total
  refine ⟨⟨live,qty,?_,?_⟩,?_⟩ <;> simp only [TickMemberWeight.member,contribution,Portfolio.unit] <;> omega

theorem side (v : valid c x.q) (nz : c.count ≠ 0) (live : x.q ≠ 0) : c.q.sign = x.q.sign := by
  have dir := v.2.1 nz
  have ok := v.1
  simp [Venue.Tick.consistent,nz] at ok
  by_cases neg : c.q < 0
  · rw [Int.sign_eq_neg_one_of_neg neg,Int.sign_eq_neg_one_of_neg (dir.mp neg)]
  · rw [Int.sign_eq_one_of_pos (show 0 < c.q by omega),Int.sign_eq_one_of_pos (show 0 < x.q by omega)]

theorem reduce (v : valid c x.q) (h : Limits x) :
    remove c x g = some d ∧ backed d = true ↔
      0 < c.count ∧ c.generation = g ∧ x.cash ≤ c.cash ∧ x.cash/Portfolio.unit ≤ c.whole ∧
      valid (leave c x) x.q ∧ d = leave c x := by
  constructor
  · rintro ⟨op,back⟩
    simp [remove,guard,Option.bind_eq_some_iff] at op
    obtain ⟨⟨_,_,pos,gen,_,same,_,cash⟩,⟨post,dir,lim⟩,rfl⟩ := op
    change backed (leave c x) = true at back
    have ge := back
    simp only [backed,Bool.and_eq_true,decide_eq_true_eq] at ge
    have good : direction (leave c x) x.q := by
      intro ne
      have sign : (leave c x).q.sign = x.q.sign :=
        (dir.resolve_left ne).trans same
      rw [← Int.sign_eq_neg_one_iff_neg,sign,Int.sign_eq_neg_one_iff_neg]
    have whole : 0 ≤ (leave c x).whole := ge.1.1.1.1
    exact ⟨pos,gen,cash,by change 0 ≤ c.whole-x.cash/Portfolio.unit at whole;omega,⟨post,good,back,lim⟩,rfl⟩
  · rintro ⟨pos,gen,cash,_,post,rfl⟩
    have same := side v (by omega) h.live
    have dir : (leave c x).count = 0 ∨ (leave c x).q.sign = c.q.sign := by
      by_cases z : (leave c x).count = 0
      · exact .inl z
      · exact .inr ((side post z h.live).trans same.symm)
    refine ⟨?_,post.2.2.1⟩
    simp [remove,guard,Option.bind_eq_some_iff]
    exact ⟨⟨v.1,v.2.2.1,pos,gen,h.live,same,h.funds.1,cash⟩,⟨post.1,dir,post.2.2.2⟩,rfl⟩

theorem added (v : valid c x.q) (h : Limits x) (old : stay = true → 0 < c.generation) :
    Venue.Tick.consistent (join c x stay) = true ∧ direction (join c x stay) x.q := by
  have count := v.1
  have live := h.live
  have dir := v.2.1
  have dir' : c.q + x.q ≠ 0 ∧ (c.q + x.q < 0 ↔ x.q < 0) := by
    by_cases z : c.count = 0
    · simp [Venue.Tick.consistent,z] at count
      omega
    · have := dir z
      simp [Venue.Tick.consistent,z] at count
      omega
  have gen : 0 < (join c x stay).generation := by
    simp only [join]
    by_cases z : c.count = 0
    · cases stay with
      | false => simp [z]
      | true => simpa using old rfl
    · simp [Venue.Tick.consistent,z] at count
      simp [z,count.1]
  refine ⟨?_,fun _ => dir'.2⟩
  have nz : (join c x stay).count ≠ 0 := Nat.succ_ne_zero _
  have qty : (join c x stay).q ≠ 0 := dir'.1
  simp [Venue.Tick.consistent,nz,gen,qty]

theorem increase (v : valid c x.q) (h : Limits x) (old : stay = true → 0 < c.generation) :
    Venue.Tick.insert c x cap stay = some d ↔
      (join c x stay).generation < 2^64 ∧ (join c x stay).count < 2^32 ∧
      (join c x stay).q.natAbs ≤ cap ∧ valid (join c x stay) x.q ∧ d = join c x stay := by
  have dir : c.count = 0 ∨ c.q.sign = x.q.sign := by
    by_cases z : c.count = 0
    · exact .inl z
    · exact .inr (side v z h.live)
  obtain ⟨good,sign⟩ := added v h old
  simp [Venue.Tick.insert,guard,Option.bind_eq_some_iff]
  constructor
  · rintro ⟨_,⟨gen,num,lim,back,env⟩,rfl⟩
    exact ⟨gen,num,lim,⟨good,sign,back,env⟩,rfl⟩
  · rintro ⟨gen,num,lim,post,rfl⟩
    exact ⟨⟨v.1,h.live,h.funds.1,h.funds.2,dir.resolve_left⟩,⟨gen,num,lim,post.2.2.1,post.2.2.2⟩,rfl⟩

end Program.TickDelta
