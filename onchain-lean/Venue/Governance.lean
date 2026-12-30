import Venue.RiskWire

/-! Governance and role changes. These operate on populated schema-7 records.
Initialization and system-program calls are separate transitions. -/
namespace Venue.Governance
open Wire CashAccounts CashWire RiskWire

abbrev Derive := List Bytes → Option (Key × UInt8)

structure Env where
  runtime : Runtime
  derive : Derive
  clock : Clock

def asBytes (k : Key) := encode 32 k.toNat
def field (a : Raw) (i n : Nat) := (a.data.drop i).take n
def record (e : Env) (a : Raw) (seeds : List Bytes) (len : Nat) (tag : Bytes) :=
  schema e.runtime a len tag && e.derive seeds == some (a.account.key,byte a 9)

def authority (e : Env) (g p : Raw) : Bool :=
  g.signer && record e p [[99,102,103]] 42 [45,39,101,43,115,72,131,40] &&
    key p 10 == g.account.key

def domain (e : Env) (d : Raw) : Bool :=
  record e d [[100,111,109,97,105,110],field d 10 2] 82 [167,191,231,63,146,41,115,27]

def market (e : Env) (d m : Raw) : Bool :=
  record e m [[109,97,114,107,101,116],field m 42 4] 83 [219,190,213,55,0,227,198,154] &&
    key m 10 == d.account.key

def state (e : Env) (m st : Raw) : Bool :=
  record e st [[109,115,116,97,116,101],field m 42 4] 51 [0,125,123,215,95,96,164,194] &&
    key st 10 == m.account.key

def risk (e : Env) (d m a : Raw) : Bool :=
  record e a [[114,105,115,107,95,115,110,97,112],field d 10 2,field m 42 4]
    243 [130,126,177,0,82,121,170,13] &&
  key a 11 == d.account.key && key a 43 == m.account.key && field a 75 4 == field m 42 4 &&
  byte a 242 ≤ 1

def role (e : Env) (d r : Raw) : Bool :=
  record e r [[114,111,108,101],field d 10 2,field r 74 4,[byte r 78],field r 42 32]
    88 [46,219,197,24,233,249,253,154] && key r 10 == d.account.key

theorem authority_iff (e : Env) (g p : Raw) :
    authority e g p = true ↔
      g.signer ∧ p.account.program = e.runtime.clearing ∧ p.executable = false ∧
      p.data.length = 42 ∧ p.data.take 8 = [45,39,101,43,115,72,131,40] ∧ byte p 8 = 7 ∧
      e.derive [[99,102,103]] = some (p.account.key,byte p 9) ∧ key p 10 = g.account.key := by
  simp [authority,record,schema,and_assoc]

def transition (old new : UInt8) : Bool :=
  (old ≤ 1 && new ≤ 1 && old != new) || (old == 2 && new == 3)

theorem status_iff (old new : UInt8) :
    transition old new = true ↔
      (old = 0 ∧ new = 1) ∨ (old = 1 ∧ new = 0) ∨ (old = 2 ∧ new = 3) := by
  simp [transition]
  grind

def setStatus (st : Raw) (rev : UInt64) (status : UInt8) : Option Raw := do
  guard (word st 42 == rev && transition (byte st 50) status)
  let next ← Transfer.next rev
  return {st with data := put st.data 42 (encode 8 next.toNat ++ [status])}

def configure (m st : Raw) (rev : UInt64) (feed : Key) (im mm : Nat) :
    Option (Raw × Raw) := do
  guard (word st 42 == rev && byte st 50 == 0 && feed != 0 &&
    im ≤ 10000 && mm < 10000 && mm ≤ im)
  let next ← Transfer.next rev
  return ({m with data := put m.data 47 (asBytes feed ++ encode 2 im ++ encode 2 mm)},
          {st with data := write64 st.data 42 next})

def renew (r : Raw) (expiry now : Int) : Option Raw := do
  guard (expiry == 0 || expiry > now)
  return {r with data := put r.data 79 (encode 8 (expiry % (2^64)).toNat ++ [if expiry == 0 then 0 else 1])}

theorem statusChange {st out : Raw} {rev : UInt64} {s : UInt8} :
    setStatus st rev s = some out ↔ word st 42 = rev ∧
      ((byte st 50 = 0 ∧ s = 1) ∨ (byte st 50 = 1 ∧ s = 0) ∨ (byte st 50 = 2 ∧ s = 3)) ∧
      ∃ x : UInt64, x.toNat = rev.toNat + 1 ∧
      out = {st with data := put st.data 42 (encode 8 x.toNat ++ [s])} := by
  simp [setStatus,guard,Option.bind_eq_some_iff,Transfer.next_iff,status_iff]
  grind

theorem configuration {m st a b : Raw} {rev : UInt64} {feed : Key} {im mm : Nat} :
    configure m st rev feed im mm = some (a,b) ↔
      word st 42 = rev ∧ byte st 50 = 0 ∧ feed ≠ 0 ∧ mm ≤ im ∧ im ≤ 10000 ∧ mm < 10000 ∧
      ∃ x : UInt64, x.toNat = rev.toNat + 1 ∧
        a = {m with data := put m.data 47 (asBytes feed ++ encode 2 im ++ encode 2 mm)} ∧
        b = {st with data := write64 st.data 42 x} := by
  simp [configure,guard,Option.bind_eq_some_iff,Transfer.next_iff]
  grind

theorem renewal {r post : Raw} {t now : Int} :
    renew r t now = some post ↔ (t = 0 ∨ now < t) ∧
    post = {r with data := put r.data 79 (encode 8 (t % (2^64)).toNat ++ [if t == 0 then 0 else 1])} := by
  simp [renew,guard,Option.bind_eq_some_iff]
  grind

structure Update where
  terms : Raw
  state : Raw
  risk : Raw
  event : Bytes

def notify (slot : Nat) (m : Raw) (rev next seq : UInt64) (bps : Nat) : Bytes :=
  [216,19,241,57,156,27,66,12,7] ++ encode 8 slot ++ field m 10 32 ++ field m 42 4 ++
  encode 8 rev.toNat ++ encode 8 next.toNat ++ encode 8 seq.toNat ++ field m 81 2 ++ encode 2 bps

def revise (slot : Nat) (m st a : Raw) (rev : UInt64) (bps : Nat) : Option Update := do
  guard (byte st 50 == 2 && word st 42 == rev && word a 169 == rev &&
    read a.data 177 2 == read m.data 79 2 && read a.data 179 2 == read m.data 81 2 &&
    0 < word a 230 && byte a 213 == 0 && bps != read m.data 81 2 &&
    bps < 10000 && bps ≤ read m.data 79 2)
  let next ← Transfer.next rev
  let seq ← Transfer.next (word a 230)
  return ⟨{m with data := put m.data 81 (encode 2 bps)}, {st with data := write64 st.data 42 next},
    {a with data := write64 (put (write64 a.data 169 next) 179 (encode 2 bps)) 230 seq},
    notify slot m rev next seq bps⟩

theorem maintenance {m st a : Raw} {slot bps : Nat} {rev : UInt64} {out : Update} :
    revise slot m st a rev bps = some out ↔
      byte st 50 = 2 ∧ word st 42 = rev ∧ word a 169 = rev ∧
      read a.data 177 2 = read m.data 79 2 ∧ read a.data 179 2 = read m.data 81 2 ∧
      0 < word a 230 ∧ byte a 213 = 0 ∧ bps ≠ read m.data 81 2 ∧
      bps < 10000 ∧ bps ≤ read m.data 79 2 ∧
      ∃ x y : UInt64, x.toNat = rev.toNat + 1 ∧ y.toNat = (word a 230).toNat + 1 ∧
      out = ⟨{m with data := put m.data 81 (encode 2 bps)}, {st with data := write64 st.data 42 x},
        {a with data := write64 (put (write64 a.data 169 x) 179 (encode 2 bps)) 230 y},
        notify slot m rev x y bps⟩ := by
  simp [revise,guard,Option.bind_eq_some_iff,Transfer.next_iff]
  grind

theorem revisionReadback {m st a : Raw} {slot bps : Nat} {rev : UInt64} {out : Update}
    (h : revise slot m st a rev bps = some out) (hm : m.data.length = 83)
    (hst : st.data.length = 51) (ha : a.data.length = 243) :
    (word out.state 42).toNat = rev.toNat + 1 ∧ word out.risk 169 = word out.state 42 ∧
    word a 169 ≠ word out.state 42 ∧ (word out.risk 230).toNat = (word a 230).toNat + 1 ∧
    read out.terms.data 81 2 = bps ∧ read out.risk.data 179 2 = bps ∧
    read out.risk.data 181 49 = read a.data 181 49 ∧
    read out.risk.data 238 5 = read a.data 238 5 := by
  obtain ⟨_,_,hold,_,_,_,_,_,hlt,_,x,y,hx,hy,rfl⟩ := maintenance.mp h
  let before := write64 a.data 169 x
  let after := put before 179 (encode 2 bps)
  have hl : before.length = 243 := (length64 _ _ _ (by omega)).trans ha
  have hb : 179 + (encode 2 bps).length ≤ before.length := by rw [width]; omega
  have hr : after.length = 243 := (overwrite _ _ _ hb).1.trans hl
  have bound : bps < 256^2 := by omega
  have ne : word a 169 ≠ x := by rw [hold]; intro he; rw [he] at hx; omega
  simp only [word]
  rw [read_write64 st.data 42 x (by omega),
    disjoint64 after 230 y (by omega) 169 8 (by decide),
    disjointPut before _ 179 169 8 hb (by left; decide), read_write64 a.data 169 x (by omega),
    read_write64 after 230 y (by omega), read_put _ _ _ _ (by omega) bound,
    disjoint64 after 230 y (by omega) 179 2 (by decide), read_put before _ _ _ (by omega) bound,
    disjoint64 after 230 y (by omega) 181 49 (by decide),
    disjointPut before _ 179 181 49 hb (by right; rw [width]; decide),
    disjoint64 a.data 169 x (by omega) 181 49 (by decide),
    disjoint64 after 230 y (by omega) 238 5 (by decide),
    disjointPut before _ 179 238 5 hb (by right; rw [width]; decide),
    disjoint64 a.data 169 x (by omega) 238 5 (by decide)]
  simp only [UInt64.ofNat_toNat]
  exact ⟨hx,trivial,ne,hy,trivial,trivial,trivial,trivial⟩

theorem staleRefused {r : Runtime} {now : Clock} {dom : Key} {xs : List Raw} {keys : Keys}
    {mid : UInt32} {leg : Rivalt.Risk.Leg} {st a : Raw}
    (stateFound : ∀ v ∈ xs, v.account.key = keys.state → v = st)
    (riskFound : ∀ v ∈ xs, v.account.key = keys.risk → v = a)
    (stale : word a 169 ≠ word st 42) :
    load r now dom xs keys mid leg = none := by
  cases h : load r now dom xs keys mid leg with
  | none => rfl
  | some row =>
    obtain ⟨_,_,s,hs,u,hu,hks,hku,_,_,_,_,heq,_⟩ := loaded h
    rw [stateFound _ hs hks,riskFound _ hu hku] at heq
    exact (stale heq).elim

def dispatch (e : Env) (ix : Bytes) (xs : List Raw) : Option (List Raw × List Bytes) := do
  let g :: p :: d :: rest := xs | none
  guard (authority e g p && domain e d)
  let tag := ix.take 8
  let rev := UInt64.ofNat (read ix 8 8)
  match rest with
  | [r] =>
    guard (role e d r && r.account.writable && tag == [36,223,162,98,168,209,75,151] && ix.length == 16)
    return ([g,p,d,← renew r (signed ix 8 8) e.clock.time],[])
  | m :: st :: tail =>
    guard (market e d m && state e m st && m.account.writable && st.account.writable)
    if tag == [101,175,83,107,200,141,155,182] && ix.length == 17 && tail.isEmpty then
      return ([g,p,d,m,← setStatus st rev (UInt8.ofNat (read ix 16 1))],[])
    if tag == [235,252,189,200,118,201,5,252] && ix.length == 52 && tail.isEmpty then
      let (a,b) ← configure m st rev (BitVec.ofNat 256 (read ix 16 32)) (read ix 48 2) (read ix 50 2)
      return ([g,p,d,a,b],[])
    let [a] := tail | none
    guard (tag == [82,251,31,123,11,149,198,159] && ix.length == 18 && risk e d m a && a.account.writable)
    let out ← revise e.clock.slot m st a rev (read ix 16 2)
    return ([g,p,d,out.terms,out.state,out.risk],[out.event])
  | _ => none

end Venue.Governance
