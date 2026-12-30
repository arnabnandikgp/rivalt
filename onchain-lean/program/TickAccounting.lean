import TickProjection

namespace Program.TickAccounting
open LeanSVM Venue CashWire TickCell TickPath

/-! Count a repeated cell once, even when the temporary removal
empties it. With unchanged exposure, the totals differ by the old
and new member contributions alone. -/
structure Totals extends Venue.Tick.Member where
  count : Nat
  whole : Int

def totals (p : Venue.Tick.Cell) : Totals := ⟨p.toMember,p.count,p.whole⟩

def sum (p q : Venue.Tick.Cell) : Totals :=
  ⟨⟨p.q+q.q,p.weight+q.weight,p.cash+q.cash⟩,p.count+q.count,p.whole+q.whole⟩

def before (a b : Site) :=
  let x := entry a.raw a.loc.offset
  if a.loc = b.loc then totals x else sum x (entry b.raw b.loc.offset)

def after (a b : Site) (c d : Venue.Tick.Cell) :=
  if a.loc = b.loc then totals d else sum c d

structure Balance (a b : Site) (c d : Venue.Tick.Cell) (g : Nat) (cap : Ptr) : Prop where
  count : (after a b c d).count = (before a b).count
  quantity : (after a b c d).q = (before a b).q
  weight : (after a b c d).weight + a.x.weight = (before a b).weight + b.x.weight
  exactCash : (after a b c d).cash + a.x.cash = (before a b).cash + b.x.cash
  whole : (after a b c d).whole + a.x.cash/Portfolio.unit = (before a b).whole + b.x.cash/Portfolio.unit
  left : Venue.Tick.backed c = true
  right : Venue.Tick.backed d = true
  bound : d.q.natAbs ≤ cap.toNat
  retained : a.loc = b.loc → d.generation = g
  generation : a.loc ≠ b.loc → d.generation = (entry b.raw b.loc.offset).generation +
    if (entry b.raw b.loc.offset).count = 0 then 1 else 0

theorem balance {a b : Site} {c d : Venue.Tick.Cell} {g : Nat} {cap : Ptr}
    (pages : Pages a b) (sz : a.raw.data.length = 4393)
    (x : a.loc.offset < 64) (y : b.loc.offset < 64) (qty : a.x.q = b.x.q)
    (ok : TickTransit.accepts a b g cap c d) : Balance a b c d g cap := by
  have rem := ok.1.2.2.1
  have ins := ok.2.2.2
  by_cases eq : a.loc = b.loc
  · have same := (stayed pages sz x eq ok.1).1
    rw [same,stay,decide_eq_true eq] at ins
    obtain ⟨gen,count,q,w,cash,whole⟩ := Venue.Tick.retained rem ins
    obtain ⟨_,_,_,_,_,_,bound,_,_,right⟩ := Venue.Tick.insertion ins
    rw [qty] at q
    refine ⟨?_,?_,?_,?_,?_,ok.1.2.2.2,right,bound,fun _ => gen,fun no => False.elim (no eq)⟩
    all_goals simp only [before,after,totals,ite_eq_left eq];omega
  · rw [(moved pages sz x y eq c).1,stay,decide_eq_false eq] at ins
    obtain ⟨gen,_,_,w,_,_,bound,_,_,right⟩ := Venue.Tick.insertion ins
    obtain ⟨count,q,cash,whole,_⟩ := Venue.Tick.differentCells rem ins
    have weight := (Venue.Tick.removal rem).2.2.2.2.1
    simp only [and_true] at gen
    refine ⟨?_,?_,?_,?_,?_,ok.1.2.2.2,right,bound,fun no => False.elim (eq no),fun _ => gen⟩
    all_goals simp only [before,after,sum,ite_eq_right eq];omega

end Program.TickAccounting
