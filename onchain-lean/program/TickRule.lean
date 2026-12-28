import TickAdmission

namespace Program.TickRule
open LeanSVM Venue Wire CashWire Governance TickCell TickPath TickDirectory

/-! Split the host rule only after the metadata, quantity and previous
location have been checked. No premise requires a successful removal
or insertion. -/
def shard (rec : Raw) := read rec.data 79 2
def generation (rec : Raw) := read rec.data 100 8

structure Metadata (l rec : Raw) (x y : Venue.Tick.Member) (orders : Bool) : Prop where
  quantity : x.q = y.q
  active : byte rec 74 = 0
  domain : key rec 42 = key l 10
  id : field rec 75 4 = field l 42 4
  shardOk : shard rec < read l.data 54 2
  pending : (byte rec 81 == 2) = orders

structure Indexed (l rec : Raw) (a b : Site) (cap : Ptr) : Prop where
  link : Metadata l rec a.x b.x false
  live : a.x.q ≠ 0
  width : 0 < read l.data 46 8 ∧ read l.data 46 8 ≤ 10^15
  old : Venue.Tick.atTick a.x (read l.data 46 8) = a.loc
  dest : Venue.Tick.atTick b.x (read l.data 46 8) = b.loc
  previous : 0 < generation rec
  location : field rec 81 27 = Venue.Tick.location a.loc (generation rec)
  limit : read l.data 56 8 = cap.toNat

def change (a b : Site) (xs : List Raw) (c d : Venue.Tick.Cell) : Venue.Tick.Change :=
  let image := final a b c d
  let start := Venue.Tick.replace xs (Venue.Tick.writeCell a.raw a.loc c)
  if a.loc = b.loc then
    ⟨Venue.Tick.replace xs image,[a.raw.account.key],Venue.Tick.location b.loc d.generation⟩
  else
    ⟨Venue.Tick.replace start image,[a.raw.account.key,b.raw.account.key],
      Venue.Tick.location b.loc d.generation⟩

def step (e : Env) (l rec : Raw) (xs : List Raw) (a b : Site) (cap : Ptr)
    (c : Venue.Tick.Cell) : Option Venue.Tick.Change := do
  if a.loc = b.loc then
    let d ← Venue.Tick.insert c b.x cap.toNat true
    return ⟨Venue.Tick.replace xs (Venue.Tick.writeCell a.raw a.loc d),[a.raw.account.key],
      Venue.Tick.location b.loc d.generation⟩
  guard (Venue.Tick.backed c)
  let pages := Venue.Tick.replace xs (Venue.Tick.writeCell a.raw a.loc c)
  let (p,y) ← Venue.Tick.find e l (shard rec) b.loc pages
  guard (Venue.Tick.backed y)
  let d ← Venue.Tick.insert y b.x cap.toNat false
  return ⟨Venue.Tick.replace pages (Venue.Tick.writeCell p b.loc d),[a.raw.account.key,p.account.key],
    Venue.Tick.location b.loc d.generation⟩

variable {e : Env} {l rec : Raw} {xs : List Raw} {a b : Site} {cap : Ptr}

theorem inactive {x y : Venue.Tick.Member} {orders : Bool} (h : Metadata l rec x y orders)
    (pending : orders = true → read rec.data 92 16 = 0)
    (flat : orders = false → x.q = 0 ∧ byte rec 81 = 0) (e : Env) (xs : List Raw) :
    Venue.Tick.migrate e l rec xs x y orders =
      some ⟨xs,[],if orders then 2 :: Creation.zeros 26 else Creation.zeros 27⟩ := by
  obtain ⟨qty,active,dom,id,sz,tag⟩ := h
  unfold shard at sz
  cases orders
  · obtain ⟨zero,head⟩ := flat rfl
    simp [Venue.Tick.migrate,guard,← qty,zero,active,dom,id,sz,head]
  · simp [Venue.Tick.migrate,guard,qty,active,dom,id,sz,tag,pending rfl]

theorem rule (h : Indexed l rec a b cap) (pa : Resolved e l (shard rec) xs a)
    (occ : occupied a.raw a.loc.offset) :
    Venue.Tick.migrate e l rec xs a.x b.x false =
      (Venue.Tick.remove (entry a.raw a.loc.offset) a.x (generation rec) >>=
        step e l rec xs a b cap) := by
  obtain ⟨⟨qty,active,dom,id,sz,tag⟩,live,⟨low,high⟩,old,dest,pos,whereAt,lim⟩ := h
  have got := found pa occ
  unfold shard at got sz
  unfold generation at pos whereAt
  have count : (a.x.q == b.x.q) = true := beq_iff_eq.mpr qty
  have neq : (a.x.q == 0) = false := by simp [live]
  simp only [Venue.Tick.migrate,count,active,dom,id,decide_eq_true sz,tag,beq_self_eq_true,
    Bool.true_and,guard,ite_true,ite_eq_right (by decide : ¬false = true),neq,
    decide_eq_true low,decide_eq_true high,old,dest,decide_eq_true pos,whereAt,got,
    TickPath.equal,decide_eq_true_eq,lim,Option.bind_eq_bind,Option.bind_some]
  rfl

end Program.TickRule
