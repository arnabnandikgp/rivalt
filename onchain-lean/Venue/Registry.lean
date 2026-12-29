import Venue.Creation

/-! Immutable layout and allocation of directories, empty pages and trader records.
The selected shard uses the runtime's first two SHA-256 output bytes. -/
namespace Venue.Registry
open Wire CashAccounts CashWire Governance Creation

def addBit (old address : Nat) := old ||| 2^(address % 64)

theorem allocation (old address i : Nat) :
    (addBit old address).testBit i = true ↔ old.testBit i ∨ i = address % 64 := by
  rw [addBit,Nat.testBit_or,Nat.testBit_two_pow,Bool.or_eq_true,decide_eq_true_eq,eq_comm (a := i)]

theorem bounded (old address : Nat) (h : old < 2^64) : addBit old address < 2^64 :=
  Nat.or_lt_two_pow h (Nat.pow_lt_pow_right (by decide) (Nat.mod_lt _ (by decide)))

def branch (parentLevel parentPrefix level path : Nat) :=
  decide (level < 10) && level+1 == parentLevel && path / 64 == parentPrefix &&
    (parentLevel != 10 || path < 16)

theorem branch_iff (p k l x : Nat) :
    branch p k l x = true ↔
    l < 10 ∧ p = l+1 ∧ (∃ i, i < 64 ∧ x = k*64+i) ∧ (p = 10 → x < 16) := by
  simp [branch]
  constructor
  · intro h
    exact ⟨by omega,by omega,⟨x%64,by omega,by omega⟩,by omega⟩
  · rintro ⟨_,_,⟨i,_,_⟩,_⟩
    omega

def biased (raw : Nat) := raw ^^^ 2^63

theorem pageUnique {x y : Nat} (parent : biased x / 64 = biased y / 64)
    (offset : biased x % 64 = biased y % 64) : x = y := by
  have h : biased x = biased y := by omega
  have := congrArg biased h
  simpa [biased,Nat.xor_assoc] using this

def mark (a : Raw) (path : Nat) : Raw :=
  {a with data := write64 a.data 26 (UInt64.ofNat (addBit (word a 26).toNat path))}

theorem marked (a : Raw) (path : Nat) (size : a.data.length = 34) :
    (mark a path).data.take 26 = a.data.take 26 ∧ (mark a path).data.length = 34 ∧
    ∀ i, (word (mark a path) 26).toNat.testBit i = true ↔
      (word a 26).toNat.testBit i ∨ i = path%64 := by
  let x := addBit (word a 26).toNat path
  have hx : x < 2^64 := bounded _ _ (word a 26).toNat_lt
  refine ⟨(overwrite a.data (encode 8 (UInt64.ofNat x).toNat) 26 (by rw [width]; omega)).2.1,
    (length64 _ _ _ (by omega)).trans size,?_⟩
  intro i
  change (UInt64.ofNat (Wire.read (write64 a.data 26 (UInt64.ofNat x)) 26 8)).toNat.testBit i = true ↔ _
  rw [read_write64 _ _ _ (by omega),UInt64.ofNat_toNat,UInt64.toNat_ofNat',Nat.mod_eq_of_lt hx]
  exact allocation _ _ _

def layoutOK (e : Env) (l : Raw) :=
  record e l [seed "risk_layout",field l 42 4] 64 [251,42,132,124,43,216,240,214]

def directory (e : Env) (p : Raw) :=
  p.account.writable && record e p [seed "rdir",field p 10 4,[byte p 14],field p 15 2,
    [byte p 17],field p 18 8] 34 [139,128,90,58,64,155,140,140]

def node (e : Env) (a : Raw) (id : Bytes) (side : UInt8) (shard : Bytes)
    (level : UInt8) (path : Bytes) : Option Raw :=
  init e a [seed "rdir",id,[side],shard,[level],path] [139,128,90,58,64,155,140,140]
    (id ++ [side] ++ shard ++ [level] ++ path ++ zeros 8)

def root (e : Env) (l a : Raw) (side : UInt8) (shard : Nat) : Option Raw := do
  guard (layoutOK e l && side ≤ 1 && shard < read l.data 54 2)
  node e a (field l 42 4) side (encode 2 shard) 10 (zeros 8)

def child (e : Env) (p a : Raw) (level : UInt8) (path : Nat) : Option (Raw × Raw) := do
  guard (directory e p && branch (byte p 17).toNat (read p.data 18 8) level.toNat path)
  let b ← node e a (field p 10 4) (byte p 14) (field p 15 2) level (encode 8 path)
  return (mark p path,b)

def page (e : Env) (p a : Raw) (raw : Nat) : Option (Raw × Raw × Bytes) := do
  guard (directory e p && byte p 17 == 0 && read p.data 18 8 == biased raw / 64)
  let id := encode 8 raw
  let header := field p 10 7 ++ id ++ encode 8 1
  let b ← init e a [seed "tick",field p 10 4,[byte p 14],field p 15 2,id]
    [238,177,195,156,207,197,64,131] (header ++ zeros 4360)
  return (mark p (biased raw),b,[69,204,227,145,209,167,37,156,7] ++ header ++ asBytes a.account.key)

def user (e : Env) (m : Raw) (mode : UInt8) :=
  record e m [seed "margin",field m 42 32,field m 74 4] 1698 [152,17,142,195,80,196,161,48] &&
    byte m 82 == 0 && byte m 78 == mode && read m.data 150 4 ≤ 16

def residual (e : Env) (d m a : Raw) : Option Raw := do
  guard (domain e d && user e m 0 && key m 10 == d.account.key &&
    read m.data 80 2 == 0 && byte m 79 ≤ 2)
  init e a [seed "trader_residual",asBytes d.account.key,field m 42 32,zeros 2]
    [115,205,174,236,228,178,15,14] (asBytes d.account.key ++ field m 42 32 ++ zeros 26)

def execution (e : Env) (financial a : Raw) (d : Bytes) (cross : UInt8) (id : Bytes)
    (shard : Nat) : Option Raw :=
  init e a [seed "exec",asBytes financial.account.key] [133,201,182,206,224,111,45,168]
    (asBytes financial.account.key ++ d ++ [cross] ++ id ++ encode 2 shard ++ zeros 27 ++
      encode 8 1 ++ zeros 8)

def flat (m : Raw) :=
  (List.range (read m.data 150 4)).all (fun i => read m.data (158+96*i) 8 == 0)

theorem flat_iff (m : Raw) : flat m = true ↔
    ∀ i, i < read m.data 150 4 → read m.data (158+96*i) 8 = 0 := by
  simp [flat]

def crossRecord (e : Env) (m a : Raw) : Option Raw := do
  guard (user e m 1 && byte m 79 == 0 && flat m)
  execution e m a (field m 10 32) 1 (zeros 4) 0

abbrev Digest := Bytes → Option UInt16

def positionRecord (e : Env) (hash : Digest) (l m p a : Raw) : Option Raw := do
  let id := field l 42 4
  let shards := read l.data 54 2
  guard (layoutOK e l && user e m 0 && key l 10 == key m 10 &&
    record e p [seed "iso",asBytes m.account.key,id,field p 42 2] 157 [103,169,71,192,114,182,83,62] &&
    key p 10 == m.account.key && byte p 44 == 0 && field p 53 4 == id && read p.data 57 8 == 0 &&
    [1,2,4,8,16,32].contains shards)
  let h ← hash (asBytes p.account.key ++ id ++ [7])
  execution e p a (field l 10 32) 0 id (h.toNat &&& (shards-1))

theorem shardRange (h n : Nat) (ok : [1,2,4,8,16,32].contains n) :
    h &&& (n-1) < n := by
  have bound : h &&& (n-1) ≤ n-1 := Nat.and_le_right
  simp at ok
  omega

/-- Signed arguments can be followed by uninterpreted bytes. The caller
has already identified one of the six registry discriminators. -/
def width (ix : Bytes) : Nat :=
  let tag := ix.take 8
  if tag == [245,184,120,68,48,199,119,65] then 11
  else if tag == [54,176,45,16,14,53,132,255] then 17
  else if tag == [20,97,74,161,90,250,122,198] then 16
  else 8

def arguments (ix : Bytes) := ix.take (width ix)

def dispatch (e : Env) (hash : Digest) (ix : Bytes) (xs : List Raw) :
    Option (List Raw × List Bytes) := do
  let tag := ix.take 8
  let n := ix.length
  match xs with
  | [g,l,m,p,a,sys] =>
    guard (payer g sys && tag == [79,3,230,252,157,180,157,189] && n == 8)
    return ([g,l,m,p,← positionRecord e hash l m p a,sys],[])
  | [g,d,m,a,sys] =>
    guard (payer g sys && tag == [194,23,98,4,101,232,40,3] && n == 8)
    return ([g,d,m,← residual e d m a,sys],[])
  | [g,p,a,sys] =>
    guard (payer g sys)
    if tag == [231,1,228,224,229,212,172,2] && n == 8 then
      return ([g,p,← crossRecord e p a,sys],[])
    let b := UInt8.ofNat (read ix 8 1)
    if tag == [245,184,120,68,48,199,119,65] && n == 11 then
      return ([g,p,← root e p a b (read ix 9 2),sys],[])
    if tag == [54,176,45,16,14,53,132,255] && n == 17 then
      let (parent,node') ← child e p a b (read ix 9 8)
      return ([g,parent,node',sys],[])
    guard (tag == [20,97,74,161,90,250,122,198] && n == 16)
    let (parent,page',event) ← page e p a (read ix 8 8)
    return ([g,parent,page',sys],[event])
  | _ => none

end Venue.Registry
