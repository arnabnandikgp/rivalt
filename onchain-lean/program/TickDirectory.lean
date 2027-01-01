import TickMigrate

namespace Program.TickDirectory
open Venue Wire CashWire Governance TickPath TickCell TickRevisit

/-! The host searches the list after replacement. The program uses
both cached pointers. Updating one cell cannot change any page key,
schema field or header. -/
variable {r l : Raw} {loc other : Venue.Tick.Location} {i n shard : Nat} {e : Env}
    {xs : List Raw} {a b : Site}

theorem header (size : r.data.length = 4393) (off : loc.offset < 64)
    (c : Venue.Tick.Cell) : (Venue.Tick.writeCell r loc c).data.take 33 = r.data.take 33 := by
  obtain ⟨one,two,_⟩ := sizes size off c
  have before (ys zs : Bytes) (k : Nat) (le : 33 ≤ k) (fits : k+zs.length ≤ ys.length) :
      (put ys k zs).take 33 = ys.take 33 := by
    have eq := congrArg (List.take 33) (overwrite ys zs k fits).2.1
    simpa only [List.take_take,Nat.min_eq_left le] using eq
  change (put (second r loc c) (3881+8*loc.offset) (Cross.enc 8 c.whole)).take 33 = _
  rw [before _ _ _ (by omega) (by rw [Cross.enc,width,two];omega),second,
    before _ _ _ (by omega) (by rw [TickPatch.length,one];omega),first,
    before _ _ _ (by decide) (by rw [width,size];decide)]

theorem sameHeader (size : r.data.length = 4393) (off : loc.offset < 64) (c : Venue.Tick.Cell) :
    TickHeader.accepts e (Venue.Tick.writeCell r loc c) l shard other ↔
    TickHeader.accepts e r l shard other := by
  let out := Venue.Tick.writeCell r loc c
  have head : out.data.take 33 = r.data.take 33 := header size off c
  have bytes (i n : Nat) (small : i+n ≤ 33) : field out i n = field r i n := by
    have eq := congrArg (fun xs : Bytes => (xs.drop i).take n) head
    simpa only [field,List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ 33-i)] using eq
  have get (i n : Nat) (small : i+n ≤ 33) : read out.data i n = read r.data i n :=
    congrArg decode (bytes i n small)
  have tag : out.data.take 8 = r.data.take 8 := by
    simpa [field] using bytes 0 8 (by decide)
  have same : out.account = r.account := rfl
  have exec : out.executable = r.executable := rfl
  have len : out.data.length = r.data.length := (sizes size off c).2.2.trans size.symm
  change TickHeader.accepts e out l shard other ↔ TickHeader.accepts e r l shard other
  simp only [TickHeader.accepts,record,RiskWire.schema,same,exec,len,tag,byte,word,RiskWire.signed,
    bytes 10 4 (by decide),get 8 1 (by decide),get 9 1 (by decide),get 14 1 (by decide),
    get 15 2 (by decide),get 17 8 (by decide),get 25 8 (by decide)]

theorem preserved (size : r.data.length = 4393) (off : loc.offset < 64) (c : Venue.Tick.Cell)
    (ok : TickHeader.accepts e r l shard other) :
    TickHeader.accepts e (Venue.Tick.writeCell r loc c) l shard other :=
  (sameHeader size off c).mpr ok

theorem lookup (key : CashAccounts.Key) (r : Raw) (xs : List Raw) :
    RiskWire.lookup (Venue.Tick.replace xs r) key =
      (RiskWire.lookup xs key).map (fun y => if y.account.key == r.account.key then r else y) := by
  rw [RiskWire.lookup,Venue.Tick.replace,List.find?_map,RiskWire.lookup]
  have eq : ((fun x : Raw => x.account.key == key) ∘
      fun y : Raw => if y.account.key == r.account.key then r else y) =
      (fun x : Raw => x.account.key == key) := by
    funext x
    by_cases yes : x.account.key = r.account.key <;> simp [Function.comp,yes]
  rw [eq]

structure Resolved (e : Env) (l : Raw) (shard : Nat) (xs : List Raw) (a : Site) : Prop where
  key : Venue.Tick.pageKey e l shard a.loc = some a.raw.account.key
  lookup : RiskWire.lookup xs a.raw.account.key = some a.raw
  header : TickHeader.accepts e a.raw l shard a.loc
  signed : -(2^63) ≤ a.loc.page ∧ a.loc.page < 2^63
  off : a.loc.offset < 64
  size : a.raw.data.length = 4393

theorem updated (pa : Resolved e l shard xs a) (pb : Resolved e l shard xs b)
    (h : Pages a b) (keys : a.raw.account.key = b.raw.account.key → a.p = b.p)
    (c : Venue.Tick.Cell) :
    Resolved e l shard (Venue.Tick.replace xs (Venue.Tick.writeCell a.raw a.loc c))
      {b with raw := middle a b c} := by
  have eq : (middle a b c).account = b.raw.account := by
    unfold middle
    split
    · next same => rw [Venue.Tick.pageIdentity,h.same same]
    · rfl
  refine ⟨?_,?_,?_,pb.signed,pb.off,?_⟩
  · change Venue.Tick.pageKey e l shard b.loc = some (middle a b c).account.key
    rw [eq,pb.key]
  · change RiskWire.lookup _ (middle a b c).account.key = some (middle a b c)
    rw [eq,lookup,pb.lookup,Venue.Tick.pageIdentity,Option.map_some]
    by_cases same : a.p = b.p
    · simp [middle,same,h.same same]
    · simp [middle,same,Ne.symm (mt keys same)]
  · change TickHeader.accepts e (middle a b c) l shard b.loc
    unfold middle
    split
    · next same => exact preserved pa.size pa.off c (by rw [h.same same];exact pb.header)
    · exact pb.header
  · change (middle a b c).data.length = 4393
    unfold middle
    split
    · exact (sizes pa.size pa.off c).2.2
    · exact pb.size

theorem found (p : Resolved e l shard xs a) (occ : occupied a.raw a.loc.offset) :
    Venue.Tick.find e l shard a.loc xs = some (a.raw,entry a.raw a.loc.offset) := by
  have ok := (TickCell.host (e := e) (l := l) (shard := shard) (a := a.raw)
    p.signed p.off (entry a.raw a.loc.offset)).mpr ⟨p.header,occ,rfl⟩
  simp [Venue.Tick.find,p.key,p.lookup,ok]

end Program.TickDirectory
