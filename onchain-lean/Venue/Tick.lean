import Venue.Registry
import Venue.Cross

/-! Exact changes for one authenticated position. A replacement in the same cell
keeps its generation even if it was the only member. -/
namespace Venue.Tick
open Wire CashAccounts CashWire Governance Creation

structure Member where
  q : Int
  weight : Int
  cash : Int

structure Cell extends Member where
  count : Nat
  generation : Nat
  whole : Int

def contribution (leg : Rivalt.Risk.Leg) (cash fraction : Nat) : Member :=
  let funds := (cash : Int)*Portfolio.unit + fraction
  ⟨leg.q,leg.basis - funds - leg.trading - leg.funding - leg.checkpoint,funds⟩

def backed (c : Cell) : Bool :=
  let residual := c.cash - c.whole * Portfolio.unit
  0 ≤ c.whole && 0 ≤ c.cash && c.cash ≤ 10^15*Portfolio.unit &&
    0 ≤ residual && residual ≤ c.count*(Portfolio.unit-1)

def consistent (c : Cell) : Bool :=
  if c.count == 0 then c.q == 0 && c.weight == 0 && c.cash == 0 else
    0 < c.generation && c.q != 0

def envelope (c : Cell) :=
  decide (c.q.natAbs * (3*10000*10^21) + c.weight.natAbs*10000 < 2^127)

def remove (c : Cell) (old : Member) (generation : Nat) : Option Cell := do
  guard (consistent c && backed c && 0 < c.count && c.generation == generation &&
    old.q != 0 && c.q.sign == old.q.sign && 0 ≤ old.cash && old.cash ≤ c.cash)
  let out : Cell := ⟨⟨c.q-old.q,c.weight-old.weight,c.cash-old.cash⟩,
    c.count-1,c.generation,c.whole-old.cash/Portfolio.unit⟩
  guard (consistent out && (out.count == 0 || out.q.sign == c.q.sign) && envelope out)
  return out

def insert (c : Cell) (x : Member) (cap : Nat) (stay : Bool) : Option Cell := do
  guard (consistent c && x.q != 0 && 0 ≤ x.cash && x.cash ≤ 10^15*Portfolio.unit &&
    (c.count == 0 || c.q.sign == x.q.sign))
  let gen := if c.count == 0 && !stay then c.generation+1 else c.generation
  let out : Cell := ⟨⟨c.q+x.q,c.weight+x.weight,c.cash+x.cash⟩,
    c.count+1,gen,c.whole+x.cash/Portfolio.unit⟩
  guard (gen < 2^64 && out.count < 2^32 && out.q.natAbs ≤ cap && backed out && envelope out)
  return out

theorem removal {c left : Cell} {x : Member} {g : Nat} (h : remove c x g = some left) :
    c.generation = g ∧ left.generation = g ∧ left.count+1 = c.count ∧
    left.q + x.q = c.q ∧ left.weight + x.weight = c.weight ∧ left.cash + x.cash = c.cash ∧
    left.whole + x.cash/Portfolio.unit = c.whole := by
  simp [remove,guard,Option.bind_eq_some_iff] at h
  obtain ⟨ha,_,rfl⟩ := h
  simp
  grind

theorem insertion {c post : Cell} {x : Member} {cap : Nat} {stay : Bool}
    (h : insert c x cap stay = some post) :
    post.generation = c.generation + (if c.count = 0 ∧ stay = false then 1 else 0) ∧
    post.count = c.count+1 ∧ post.q = c.q+x.q ∧ post.weight = c.weight+x.weight ∧
    post.cash = c.cash+x.cash ∧ post.whole = c.whole+x.cash/Portfolio.unit ∧
    post.q.natAbs ≤ cap ∧ post.count < 2^32 ∧ post.generation < 2^64 ∧ backed post := by
  simp [insert,guard,Option.bind_eq_some_iff] at h
  obtain ⟨_,hb,rfl⟩ := h
  simp
  grind

theorem retained {c left post : Cell} {x y : Member} {cap g : Nat}
    (before : remove c x g = some left) (after : insert left y cap true = some post) :
    post.generation = g ∧ post.count = c.count ∧
    post.q+x.q = c.q+y.q ∧ post.weight+x.weight = c.weight+y.weight ∧
    post.cash+x.cash = c.cash+y.cash ∧
    post.whole+x.cash/Portfolio.unit = c.whole+y.cash/Portfolio.unit := by
  have hr := removal before
  have hi := insertion after
  simp only [reduceCtorEq,and_false,ite_false] at hi
  omega

structure Location where
  side : UInt8
  page : Int
  offset : Nat
  deriving DecidableEq, BEq

def atTick (x : Member) (width : Nat) : Location :=
  let tick := (x.weight*x.q.sign) / ((x.q.natAbs : Int)*width*Portfolio.quantum)
  ⟨if x.q < 0 then 1 else 0,tick/64,(tick%64).toNat⟩

theorem splitTick (x : Member) (width : Nat) :
    let l := atTick x width
    l.offset < 64 ∧ l.page*64 + l.offset =
      (x.weight*x.q.sign) / ((x.q.natAbs : Int)*width*Portfolio.quantum) := by
  simp only [atTick]
  omega

def pageKey (e : Env) (l : Raw) (shard : Nat) (loc : Location) : Option Key :=
  (e.derive [seed "tick",field l 42 4,[loc.side],encode 2 shard,Cross.enc 8 loc.page]).map Prod.fst

def page (e : Env) (l : Raw) (shard : Nat) (loc : Location) (a : Raw) : Option Cell := do
  let id := field l 42 4
  guard (-(2^63) ≤ loc.page && loc.page < 2^63 && loc.offset < 64 &&
    record e a [seed "tick",id,[loc.side],encode 2 shard,Cross.enc 8 loc.page]
      4393 [238,177,195,156,207,197,64,131] &&
    a.account.writable && field a 10 4 == id && byte a 14 == loc.side &&
    read a.data 15 2 == shard && RiskWire.signed a.data 17 8 == loc.page && word a 25 == 1)
  let off := 41+60*loc.offset
  let count := read a.data off 4
  guard ((read a.data 33 8).testBit loc.offset == decide (0 < count))
  return ⟨⟨RiskWire.signed a.data (off+12) 16,RiskWire.signed a.data (off+28) 16,
    read a.data (off+44) 16⟩,count,read a.data (off+4) 8,read a.data (3881+8*loc.offset) 8⟩

def writeCell (a : Raw) (loc : Location) (c : Cell) : Raw :=
  let mask := 2^loc.offset
  let old := read a.data 33 8
  let bitmap := if c.count == 0 then old &&& (2^64-1-mask) else old ||| mask
  let cell := encode 4 c.count ++ encode 8 c.generation ++ Cross.enc 16 c.q ++
    Cross.enc 16 c.weight ++ Cross.enc 16 c.cash
  let b := put (put a.data 33 (encode 8 bitmap)) (41+60*loc.offset) cell
  {a with data := put b (3881+8*loc.offset) (Cross.enc 8 c.whole)}

def find (e : Env) (l : Raw) (shard : Nat) (loc : Location) (xs : List Raw) : Option (Raw × Cell) := do
  let k ← pageKey e l shard loc
  let a ← RiskWire.lookup xs k
  return (a,← page e l shard loc a)

def replace (xs : List Raw) (a : Raw) := xs.map fun b =>
  if b.account.key == a.account.key then a else b

def location (loc : Location) (generation : Nat) : Bytes :=
  [1,loc.side] ++ Cross.enc 8 loc.page ++ [UInt8.ofNat loc.offset] ++ encode 8 1 ++ encode 8 generation

structure Change where
  pages : List Raw
  used : List Key
  location : Bytes

def migrate (e : Env) (l rec : Raw) (xs : List Raw) (old new : Member)
    (orders : Bool) : Option Change := do
  let shard := read rec.data 79 2
  let width := read l.data 46 8
  let cap := read l.data 56 8
  guard (old.q == new.q && byte rec 74 == 0 && key rec 42 == key l 10 &&
    field rec 75 4 == field l 42 4 && shard < read l.data 54 2 &&
    ((byte rec 81 == 2) == orders))
  if orders then
    guard (read rec.data 92 16 == 0)
    return ⟨xs,[],2 :: zeros 26⟩
  if old.q == 0 then
    guard (byte rec 81 == 0)
    return ⟨xs,[],zeros 27⟩
  guard (0 < width && width ≤ 10^15)
  let src := atTick old width
  let dst := atTick new width
  let gen := read rec.data 100 8
  guard (0 < gen && field rec 81 27 == location src gen)
  let (a,c) ← find e l shard src xs
  let left ← remove c old gen
  if src == dst then
    let updated ← insert left new cap true
    return ⟨replace xs (writeCell a src updated),[a.account.key],location dst updated.generation⟩
  guard (backed left)
  let pages := replace xs (writeCell a src left)
  let (b,other) ← find e l shard dst pages
  guard (backed other)
  let updated ← insert other new cap false
  return ⟨replace pages (writeCell b dst updated),[a.account.key,b.account.key],location dst updated.generation⟩

theorem pageIdentity (a : Raw) (loc : Location) (c : Cell) :
    (writeCell a loc c).account = a.account := rfl

theorem outside {xs : List Raw} {a b : Raw} (inBank : b ∈ xs) (other : b.account.key ≠ a.account.key) :
    b ∈ replace xs a := by
  apply List.mem_map.mpr
  exact ⟨b,inBank,by simp [other]⟩

theorem differentCells {c left d right : Cell} {x y : Member} {cap g : Nat}
    (before : remove c x g = some left) (after : insert d y cap false = some right) :
    left.count+right.count = c.count+d.count ∧
    left.q+right.q+x.q = c.q+d.q+y.q ∧
    left.cash+right.cash+x.cash = c.cash+d.cash+y.cash ∧
    left.whole+right.whole+x.cash/Portfolio.unit = c.whole+d.whole+y.cash/Portfolio.unit ∧
    (d.count = 0 → right.generation = d.generation+1) := by
  have hr := removal before
  have hi := insertion after
  simp only [and_true] at hi
  split at hi <;> omega

end Venue.Tick
