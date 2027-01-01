import FirmSurface

namespace Program.FirmInterval
open Venue Wire
open FirmSurface

structure Terms where
  family : Nat
  ttl : Nat
  longCap : Nat
  shortCap : Nat
  bids : List Segment
  asks : List Segment

def header (t : Terms) :=
  (t.family == 1 || t.family == 2) && 1 ≤ t.ttl && t.ttl ≤ 800 &&
    t.longCap ≤ 100000000 && t.shortCap ≤ 100000000 &&
    (!t.bids.isEmpty || !t.asks.isEmpty) && t.bids.length ≤ 64 && t.asks.length ≤ 64

def bounds (t : Terms) : Option (Nat × Nat) := do
  guard (header t)
  let bid ← scan (t.family == 1) 0 0 t.bids
  let ask ← scan (t.family == 1) 0 0 t.asks
  guard (bid+1+ask ≤ 1000000000)
  return (bid+1,1000000000-ask)

def Prices (buy : Bool) (anchor first : Nat) : List Segment → Prop
  | [] => True
  | r :: rs =>
    (∀ lot, first ≤ lot → lot < r.stop →
      let px := if buy then anchor + spread r first lot else anchor - spread r first lot
      1 ≤ px ∧ px ≤ 1000000000) ∧ Prices buy anchor r.stop rs

def Safe (t : Terms) (anchor : Nat) :=
  1 ≤ anchor ∧ anchor ≤ 1000000000 ∧ Prices false anchor 0 t.bids ∧ Prices true anchor 0 t.asks

variable {t : Terms} {lo hi anchor : Nat}

theorem marginal (low : 1 ≤ anchor) (high : anchor ≤ 1000000000)
    (buy : Bool) (first : Nat) (rs : List Segment) :
    Prices buy anchor first rs ↔
      Within (if buy then 1000000000-anchor else anchor-1) first rs := by
  induction rs generalizing first with
  | nil => simp [Prices,Within]
  | cons r rs ih =>
    rw [Prices,Within,ih]
    apply and_congr_left'
    apply forall_congr'
    intro lot
    apply forall_congr'
    intro _
    apply forall_congr'
    intro _
    cases buy <;> simp only [ite_true,Bool.false_eq_true,ite_false] <;> omega

theorem parts (ok : bounds t = some (lo,hi)) :
    header t = true ∧ ∃ bid ask,
      scan (t.family == 1) 0 0 t.bids = some bid ∧
      scan (t.family == 1) 0 0 t.asks = some ask ∧
      bid+1+ask ≤ 1000000000 ∧ lo = bid+1 ∧ hi = 1000000000-ask := by
  simp [bounds,guard,Option.bind_eq_some_iff] at ok
  grind

theorem tight (ok : bounds t = some (lo,hi)) (a : Nat) :
    (lo ≤ a ∧ a ≤ hi) ↔ Safe t a := by
  obtain ⟨_,bid,ask,bids,asks,room,rfl,rfl⟩ := parts ok
  by_cases valid : 1 ≤ a ∧ a ≤ 1000000000
  · rw [Safe,marginal valid.1 valid.2 false,marginal valid.1 valid.2 true]
    have buy := exactBound asks (1000000000-a)
    have sell := exactBound bids (a-1)
    simp only [ite_true,Bool.false_eq_true,ite_false,Nat.zero_le,true_and] at buy sell ⊢
    rw [← buy,← sell]
    omega
  · unfold Safe;omega

theorem endpoints (ok : bounds t = some (lo,hi)) :
    Safe t lo ∧ Safe t hi ∧ ¬ Safe t (lo-1) ∧ ¬ Safe t (hi+1) := by
  simp only [← tight ok]
  obtain ⟨_,_,_,_,_,_,rfl,rfl⟩ := parts ok
  omega

theorem possible (heads : header t) {bid ask : Nat}
    (bids : scan (t.family == 1) 0 0 t.bids = some bid)
    (asks : scan (t.family == 1) 0 0 t.asks = some ask) :
    (bounds t).isSome = true ↔ ∃ a, Safe t a := by
  by_cases room : bid+1+ask ≤ 1000000000
  · have yes : bounds t = some (bid+1,1000000000-ask) := by
      simp [bounds,heads,bids,asks,room,guard]
    exact ⟨fun _ => ⟨_,(endpoints yes).1⟩,fun _ => by rw [yes];rfl⟩
  · have no : bounds t = none := by simp [bounds,guard,heads,bids,asks,room]
    rw [no]
    constructor
    · intro bad;contradiction
    · rintro ⟨a,lo,hi,left,right⟩
      have l := (exactBound bids (a-1)).mpr ⟨Nat.zero_le _,(marginal lo hi false _ _).mp left⟩
      have r := (exactBound asks (1000000000-a)).mpr ⟨Nat.zero_le _,(marginal lo hi true _ _).mp right⟩
      omega

end Program.FirmInterval
