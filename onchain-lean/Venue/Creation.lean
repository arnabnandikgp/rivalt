import Venue.Governance

/-! Allocation model for fresh, zero-lamport system accounts. The runtime supplies
canonical addresses and atomic account creation. System rent and mint CPIs are
separate obligations, including prefunded-account behavior. -/
namespace Venue.Creation
open Wire CashAccounts CashWire Governance

def seed (s : String) := s.toUTF8.data.toList
def zeros (n : Nat) : Bytes := List.replicate n 0

def init (e : Env) (a : Raw) (seeds : List Bytes) (tag payload : Bytes) : Option Raw := do
  let (k,bump) ← e.derive seeds
  guard (a.account.key == k && a.account.program == 0 && a.account.writable &&
    !a.executable && a.data.isEmpty)
  return {a with account := {a.account with program := e.runtime.clearing}, data := tag ++ [7,bump] ++ payload}

theorem init_iff {e : Env} {a post : Raw} {seeds : List Bytes} {tag payload : Bytes} :
    init e a seeds tag payload = some post ↔
      a.account.program = 0 ∧ a.account.writable ∧ a.executable = false ∧ a.data = [] ∧
      ∃ b, e.derive seeds = some (a.account.key,b) ∧
      post = {a with account := {a.account with program := e.runtime.clearing}, data := tag ++ [7,b] ++ payload} := by
  simp [init, guard, Option.bind_eq_some_iff, Prod.exists]
  grind

theorem singleUse {e : Env} {a post : Raw} {seeds : List Bytes} {tag payload : Bytes}
    (h : init e a seeds tag payload = some post) (s : List Bytes) (x y : Bytes) :
    init e post s x y = none := by
  obtain ⟨_,_,_,_,_,_,rfl⟩ := init_iff.mp h
  cases he : init e _ s x y with
  | none => rfl
  | some z =>
    have := (init_iff.mp he).2.2.2.1
    simp at this

def payer (a sys : Raw) : Bool :=
  a.signer && a.account.writable && sys.account.key == 0 && sys.executable

def localGov : Key := BitVec.ofNat 256 (decode
  [153,59,178,134,46,20,251,151,169,111,86,232,15,207,19,36,
   105,251,198,205,40,48,246,157,59,246,96,228,131,236,205,205])

def protocol (e : Env) (g p : Raw) : Option Raw := do
  guard (g.account.key == localGov)
  init e p [seed "cfg"] [45,39,101,43,115,72,131,40] (asBytes g.account.key)

def domainAccounts (e : Env) (mint d auth vault ledger token : Raw) (id : Nat) :
    Option (Raw × Raw × Raw) := do
  guard (id == 0 && token.executable && token.account.key == e.runtime.token &&
    mint.account.program == e.runtime.token && mint.data.length == 82 && byte mint 44 == 6 &&
    byte mint 45 == 1 && read mint.data 46 4 == 0)
  let shard := zeros 2
  let (v,vb) ← e.derive [seed "vault",shard,shard,asBytes mint.account.key]
  let (a,ab) ← e.derive [seed "vault_auth",shard,shard]
  guard (a == auth.account.key && v == vault.account.key && vault.account.program == 0 &&
    vault.account.writable && vault.data.isEmpty && !vault.executable)
  let cfg ← init e d [seed "domain",shard] [167,191,231,63,146,41,115,27]
    (shard ++ asBytes mint.account.key ++ asBytes v ++ [vb,ab] ++ zeros 4)
  let cash ← init e ledger [seed "cash",shard,shard] [127,58,92,88,165,5,130,155]
    (asBytes d.account.key ++ zeros 34)
  let physical := {vault with account := {vault.account with program := e.runtime.token}, data := asBytes mint.account.key ++ asBytes a ++ zeros 44 ++ [1] ++ zeros 56}
  return (cfg,physical,cash)

def list (e : Env) (d m st : Raw) (id : UInt32) (cross : UInt8) : Option (Raw × Raw × Raw) := do
  guard (d.account.writable && read d.data 78 4 == id.toNat && cross ≤ 1 && id.toNat + 1 < 2^32)
  let mid := encode 4 id.toNat
  let a ← init e m [seed "market",mid] [219,190,213,55,0,227,198,154]
    (asBytes d.account.key ++ mid ++ [cross] ++ zeros 36)
  let b ← init e st [seed "mstate",mid] [0,125,123,215,95,96,164,194]
    (asBytes m.account.key ++ encode 8 1 ++ [0])
  return ({d with data := put d.data 78 (encode 4 (id.toNat+1))},a,b)

def signing (e : Env) (d a : Raw) (genesis : Bytes) : Option Raw := do
  guard (genesis.length == 32 && decode genesis != 0)
  init e a [seed "sign",asBytes d.account.key] [98,116,34,233,142,15,157,99]
    (asBytes d.account.key ++ genesis ++ encode 2 7)

def grant (e : Env) (d m a : Raw) (tag : UInt8) (key : Key) (expiry : Int) : Option Raw := do
  guard (1 ≤ tag && tag ≤ 3 && key != 0 && expiry > e.clock.time)
  init e a [seed "role",field d 10 2,field m 42 4,[tag],asBytes key]
    [46,219,197,24,233,249,253,154]
    (asBytes d.account.key ++ asBytes key ++ field m 42 4 ++ [tag] ++
      encode 8 (expiry % 2^64).toNat ++ [1])

def margin (e : Env) (owner d a : Raw) (id : UInt32) (mode : UInt8) : Option Raw := do
  guard (mode ≤ 1)
  let code := encode 4 id.toNat
  init e a [seed "margin",asBytes owner.account.key,code] [152,17,142,195,80,196,161,48]
    (asBytes d.account.key ++ asBytes owner.account.key ++ code ++ [mode] ++
     zeros 22 ++ encode 8 1 ++ zeros 1589)

def isolated (e : Env) (owner a m p : Raw) (sub : UInt16) : Option (Raw × Raw) := do
  guard (record e a [seed "margin",asBytes owner.account.key,field a 74 4] 1698
      [152,17,142,195,80,196,161,48] && key a 42 == owner.account.key && a.account.writable &&
    byte a 78 == 0 && byte a 79 == 0 && byte a 82 == 0 && read a.data 150 4 ≤ 16 &&
    record e m [seed "market",field m 42 4] 83 [219,190,213,55,0,227,198,154] &&
    key m 10 == key a 10)
  let children := read a.data 99 2 + 1
  guard (children < 65536)
  let next ← Transfer.next (word a 101)
  let sid := encode 2 sub.toNat
  let ip ← init e p [seed "iso",asBytes a.account.key,field m 42 4,sid] [103,169,71,192,114,182,83,62]
    (asBytes a.account.key ++ sid ++ zeros 9 ++ field m 42 4 ++ zeros 72 ++ encode 8 1 ++ zeros 20)
  return ({a with data := put (write64 a.data 101 next) 99 (encode 2 children)},ip)

def layout (e : Env) (m l : Raw) (tick shards cap : Nat) : Option Raw := do
  guard (record e m [seed "market",field m 42 4] 83 [219,190,213,55,0,227,198,154] &&
    0 < tick && tick ≤ 1000000000000000 && [1,2,4,8,16,32].contains shards && 0 < cap)
  init e l [seed "risk_layout",field m 42 4] [251,42,132,124,43,216,240,214]
    (field m 10 36 ++ encode 8 tick ++ encode 2 shards ++ encode 8 cap)

/-- Account decoding consumes only seed arguments. Handler decoding needs the
entire declared prefix. Both ignore extension bytes. -/
def shape (ix : Bytes) : Nat × Nat × Nat :=
  let tag := ix.take 8
  if tag == [188,233,252,106,134,146,202,91] then (3,8,8)
  else if tag == [19,155,72,104,164,192,3,68] then (4,13,13)
  else if tag == [200,131,91,231,9,201,110,148] then (5,10,10)
  else if tag == [1,83,85,71,13,123,34,84] then (5,8,26)
  else if tag == [62,83,162,51,66,75,126,213] then (5,8,40)
  else if tag == [218,234,128,15,82,33,236,253] then (6,41,49)
  else if tag == [161,93,3,53,190,113,67,32] then (6,12,13)
  else if tag == [124,183,101,247,63,234,219,165] then (9,10,10)
  else (0,0,0)

def arguments (ix : Bytes) := ix.take (shape ix).2.2

def dispatch (e : Env) (ix : Bytes) (xs : List Raw) : Option (List Raw) := do
  let tag := ix.take 8
  let n := ix.length
  let u := read ix 8 4
  let f := UInt8.ofNat (read ix 12 1)
  match xs with
  | [g,p,sys] =>
    guard (payer g sys && tag == [188,233,252,106,134,146,202,91] && n == 8)
    return [g,← protocol e g p,sys]
  | [g,p,mint,d,auth,v,l,t,sys] =>
    guard (payer g sys && authority e g p && tag == [124,183,101,247,63,234,219,165] && n == 10)
    let (cfg,vault,cash) ← domainAccounts e mint d auth v l t (read ix 8 2)
    return [g,p,mint,cfg,auth,vault,cash,t,sys]
  | [g,p,d,m,a,sys] =>
    guard (payer g sys && authority e g p && domain e d)
    if tag == [161,93,3,53,190,113,67,32] && n == 13 then
      let (d',m',st) ← list e d m a (UInt32.ofNat u) f
      return [g,p,d',m',st,sys]
    guard (tag == [218,234,128,15,82,33,236,253] && n == 49 && market e d m)
    let r ← grant e d m a (UInt8.ofNat (read ix 8 1)) (BitVec.ofNat 256 (read ix 9 32)) (RiskWire.signed ix 41 8)
    return [g,p,d,m,r,sys]
  | [g,p,d,a,sys] =>
    guard (payer g sys)
    if tag == [200,131,91,231,9,201,110,148] && n == 10 then
      let (m,ip) ← isolated e g p d a (UInt16.ofNat (read ix 8 2))
      return [g,m,d,ip,sys]
    guard (authority e g p)
    if tag == [1,83,85,71,13,123,34,84] && n == 26 then
      return [g,p,d,← layout e d a (read ix 8 8) (read ix 16 2) (read ix 18 8),sys]
    guard (domain e d && tag == [62,83,162,51,66,75,126,213] && n == 40)
    return [g,p,d,← signing e d a (ix.drop 8),sys]
  | [g,d,a,sys] =>
    guard (payer g sys && domain e d && tag == [19,155,72,104,164,192,3,68] && n == 13)
    return [g,d,← margin e g d a (UInt32.ofNat u) f,sys]
  | _ => none

theorem newMargin {e : Env} {owner d a out : Raw} {id : UInt32} {mode : UInt8} :
    margin e owner d a id mode = some out ↔
      mode ≤ 1 ∧ a.account.program = 0 ∧ a.account.writable ∧ a.executable = false ∧ a.data = [] ∧
      ∃ bump, e.derive [seed "margin",asBytes owner.account.key,encode 4 id.toNat] =
          some (a.account.key,bump) ∧
        out = {a with account := {a.account with program := e.runtime.clearing}, data := (
          [152,17,142,195,80,196,161,48,7,bump] ++ asBytes d.account.key ++
          asBytes owner.account.key ++ encode 4 id.toNat ++ [mode] ++ zeros 22 ++
          encode 8 1 ++ zeros 1589)} := by
  simp [margin, guard, Option.bind_eq_some_iff, init_iff, List.append_assoc]

theorem zeroMargin {e : Env} {owner d a out : Raw} {id : UInt32} {mode : UInt8}
    (h : margin e owner d a id mode = some out) :
    out.data.length = 1698 ∧ word out 83 = 0 ∧ word out 91 = 0 ∧
      read out.data 99 2 = 0 ∧ word out 101 = 1 ∧ read out.data 150 4 = 0 ∧
      word out 154 = 0 ∧ byte out 82 = 0 := by
  obtain ⟨_,_,_,_,_,bump,_,rfl⟩ := newMargin.mp h
  have escape : (zeros 1589).length = 1589 := List.length_replicate
  have empty (xs : Bytes) (hlen : xs.length = 79) :
      let b := xs ++ zeros 22 ++ encode 8 1 ++ zeros 1589
      b.length = 1698 ∧ Wire.read b 83 8 = 0 ∧ Wire.read b 91 8 = 0 ∧
      Wire.read b 99 2 = 0 ∧ Wire.read b 101 8 = 1 ∧ Wire.read b 150 4 = 0 ∧
      Wire.read b 154 8 = 0 ∧ Wire.read b 82 1 = 0 := by
    simp only [List.append_assoc, Wire.read, List.drop_append (l₁ := xs), List.nil_append, List.length_append, hlen, escape,
      List.drop_eq_nil_of_le (by omega : xs.length ≤ 83),
      List.drop_eq_nil_of_le (by omega : xs.length ≤ 91),
      List.drop_eq_nil_of_le (by omega : xs.length ≤ 99),
      List.drop_eq_nil_of_le (by omega : xs.length ≤ 101),
      List.drop_eq_nil_of_le (by omega : xs.length ≤ 150),
      List.drop_eq_nil_of_le (by omega : xs.length ≤ 154),
      List.drop_eq_nil_of_le (by omega : xs.length ≤ 82)]
    decide
  generalize he : [152,17,142,195,80,196,161,48,7,bump] ++ asBytes d.account.key ++
    asBytes owner.account.key ++ encode 4 id.toNat ++ [mode] = header
  have hw : header.length = 79 := by rw [← he]; simp [asBytes, width]
  obtain ⟨a1,a2,a3,a4,a5,a6,a7,a8⟩ := empty _ hw
  simp only [byte,word,a1,a2,a3,a4,a5,a6,a7,a8]
  decide

theorem nextMarket {e : Env} {d m st a b c : Raw} {id : UInt32} {cross : UInt8}
    (h : list e d m st id cross = some (a,b,c)) (size : d.data.length = 82) :
    read d.data 78 4 = id.toNat ∧ read a.data 78 4 = id.toNat + 1 ∧
    a.data.take 78 = d.data.take 78 ∧ cross ≤ 1 ∧
    ∃ bump, c.data = [0,125,123,215,95,96,164,194,7,bump] ++
      asBytes m.account.key ++ encode 8 1 ++ [0] := by
  simp [list,guard,Option.bind_eq_some_iff] at h
  obtain ⟨⟨_,hold,hc,hbound⟩,s,_,t,ht,rfl,rfl,rfl⟩ := h
  obtain ⟨_,_,_,_,bump,_,rfl⟩ := init_iff.mp ht
  refine ⟨hold,read_put d.data 78 4 (id.toNat+1) (by omega) (by omega),?_,hc,bump,?_⟩
  · exact (overwrite d.data (encode 4 (id.toNat+1)) 78 (by rw [width]; omega)).2.1
  · simp [List.append_assoc]

theorem layoutSizing (shards : Nat) :
    [1,2,4,8,16,32].contains shards = true ↔ ∃ k : Nat, k ≤ 5 ∧ shards = 2^k := by
  simp
  constructor
  · rintro (rfl|rfl|rfl|rfl|rfl|rfl)
    · exact ⟨0,by decide,rfl⟩
    · exact ⟨1,by decide,rfl⟩
    · exact ⟨2,by decide,rfl⟩
    · exact ⟨3,by decide,rfl⟩
    · exact ⟨4,by decide,rfl⟩
    · exact ⟨5,by decide,rfl⟩
  · rintro ⟨k,h,rfl⟩
    have : k = 0 ∨ k = 1 ∨ k = 2 ∨ k = 3 ∨ k = 4 ∨ k = 5 := by omega
    rcases this with rfl|rfl|rfl|rfl|rfl|rfl <;> decide

end Venue.Creation
