import Venue.Registry

/-! Schema-7 local risk snapshots. The oracle is the test program. Publication
time, receipt time and the funding boundary are distinct. -/
namespace Venue.Observation
open Wire CashAccounts CashWire Governance Creation

def nextTime (t length : Nat) := t + (length - t%length)

theorem boundary (t length : Nat) (h : 0 < length) :
    t < nextTime t length ∧ nextTime t length ≤ t + length ∧
    nextTime t length = (t / length + 1) * length := by
  have := Nat.mod_lt t h
  have he := Nat.mod_add_div t length
  rw [Nat.add_mul,Nat.one_mul,Nat.mul_comm (t/length)]
  unfold nextTime
  omega

def initRisk (e : Env) (d m st a : Raw) (confidence : Nat) : Option Raw := do
  let next := nextTime e.clock.time.toNat 3600
  guard (byte st 50 == 0 && key m 47 != 0 && confidence < 10000 &&
    0 ≤ e.clock.time && next < 2^63)
  init e a [seed "risk_snap",field d 10 2,field m 42 4] [130,126,177,0,82,121,170,13]
    ([1] ++ asBytes d.account.key ++ asBytes m.account.key ++ field m 42 4 ++
      zeros 88 ++ encode 2 confidence ++ field st 42 8 ++ zeros 28 ++ encode 8 next ++
      [0] ++ encode 8 1 ++ zeros 21)

def initFund (e : Env) (m st a fund acc : Raw) (ix : Bytes) : Option (Raw × Raw × Raw) := do
  let n := read ix 29 4
  let compressed := read ix 8 1
  guard (byte st 50 == 0 && byte a 10 == 1 && word a 230 == 0 && a.account.writable &&
    compressed ≤ 1 && 0 < read ix 9 8 && read ix 9 8 ≤ 10^15 &&
    read ix 17 2 ≤ 10000 && read ix 19 2 ≤ 10000 && 0 < read ix 21 8 &&
    0 < n && n ≤ 32 && ix.length == 33 + 4*n)
  let makers := (List.range n).map (fun i => read ix (33 + 4*i) 4)
  guard (decide (makers.Pairwise (· < ·)) && 0 ≤ e.clock.time && read a.data 181 24 == 0)
  let f ← init e fund [seed "fund",field m 42 4] [156,157,93,167,83,115,176,112]
    (asBytes m.account.key ++ ix.drop 8 ++ zeros (88+4*(32-n)))
  let x ← init e acc [seed "fund_acc",field m 42 4] [251,204,54,250,248,132,212,22]
    (asBytes m.account.key ++ zeros 108)
  let next := nextTime e.clock.time.toNat (if compressed == 1 then 60 else 3600)
  guard (next < 2^63)
  return ({a with data := put (put a.data 10 [2]) 205 (encode 8 next)},f,x)

def sameSource (old src : Key) (prev seq original current : UInt64) : Bool :=
  prev == 0 || (if old == src then prev < seq else original < current)

theorem source_iff (old src : Key) (prev seq original current : UInt64) :
    sameSource old src prev seq original current = true ↔
      (prev ≠ 0 → ((old = src ∧ prev < seq) ∨ (old ≠ src ∧ original < current))) := by
  simp [sameSource]
  grind

def recent (clock : RiskWire.Clock) (slot : Nat) (time : Int) : Bool :=
  slot ≤ clock.slot && clock.slot-slot ≤ 4000 &&
    0 ≤ time && time ≤ clock.time && clock.time-time ≤ 600

theorem fresh_iff (clock : RiskWire.Clock) (slot : Nat) (time : Int) :
    recent clock slot time = true ↔
      slot ≤ clock.slot ∧ clock.slot ≤ slot+4000 ∧
      0 ≤ time ∧ time ≤ clock.time ∧ clock.time ≤ time+600 := by
  simp [recent]; omega

def approve (clock : RiskWire.Clock) (a m st f : Raw) : Bool :=
  let price := RiskWire.signed f.data 54 16
  let confidence := read f.data 70 16
  let time := RiskWire.signed f.data 94 8
  let slot := read f.data 86 8
  byte f 8 == 1 && 0 < word f 46 && field f 42 4 == field m 42 4 &&
    0 < price && price ≤ 10^15 && confidence * 10000 ≤ price.toNat * read a.data 167 2 &&
    recent clock slot time && read a.data 119 8 ≤ slot && RiskWire.signed a.data 127 8 ≤ time &&
    sameSource (key a 79) f.account.key (word a 111) (word f 46) (word a 169) (word st 42)

def projected (a m st f : Raw) (seq : UInt64) : Raw :=
  let publication := asBytes f.account.key ++ field f 46 8 ++ field f 86 16 ++ field f 54 32
  let terms := field st 42 8 ++ field m 79 4
  {a with data := write64 (put (put a.data 79 publication) 169 terms) 230 seq}

def event (slot : Nat) (a m st f : Raw) (seq : UInt64) :=
  [240,3,252,101,106,31,252,36,7] ++ field a 11 32 ++ field m 42 4 ++ asBytes f.account.key ++
  field f 46 8 ++ field f 86 16 ++ encode 8 slot ++ field f 54 32 ++ field st 42 8 ++
  encode 8 seq.toNat ++ field a 214 8

def refresh (e : Env) (oracle : Key) (lookup : Derive) (m st a f : Raw) :
    Option (Raw × Bytes) := do
  guard (key m 47 == f.account.key && !f.executable && !f.account.writable &&
    f.account.program == oracle && f.data.length == 102 &&
    f.data.take 8 == [150,75,196,146,249,28,174,83] &&
    lookup [seed "mark",field f 10 32,field m 42 4] == some (f.account.key,byte f 9))
  guard (approve e.clock a m st f)
  let seq ← Transfer.next (word a 230)
  return (projected a m st f seq, event e.clock.slot a m st f seq)

def funding (e : Env) (m f : Raw) : Bool :=
  record e f [seed "fund",field m 42 4] 283 [156,157,93,167,83,115,176,112] &&
  key f 10 == m.account.key && byte f 42 ≤ 1 && read f.data 63 4 ≤ 32

def retain (e : Env) (a fund : Raw) : Raw :=
  let now := encode 8 (e.clock.time % 2^64).toNat
  let off := 67 + 4*read fund.data 63 4
  let atBoundary := field a 135 16 ++ field a 127 8 ++ now ++ field a 79 40
  let data := if e.clock.time ≤ RiskWire.signed a.data 205 8 then put fund.data off atBoundary
              else fund.data
  {fund with data := put data (off+72) (now ++ encode 8 e.clock.slot)}

theorem afterBoundary {e : Env} {a fund : Raw} (h : RiskWire.signed a.data 205 8 < e.clock.time)
    (size : fund.data.length = 283) (n : read fund.data 63 4 ≤ 32) :
    let k := 67 + 4*read fund.data 63 4 + 72
    (retain e a fund).data.take k = fund.data.take k ∧
    ((retain e a fund).data.drop k).take 16 =
      encode 8 (e.clock.time % 2^64).toNat ++ encode 8 e.clock.slot := by
  let v := encode 8 (e.clock.time % 2^64).toNat ++ encode 8 e.clock.slot
  have w : v.length = 16 := by simp [v,width]
  have hp := overwrite fund.data v (67+4*read fund.data 63 4+72) (by omega)
  dsimp only at hp
  rw [w] at hp
  simp only [retain,show ¬e.clock.time ≤ RiskWire.signed a.data 205 8 from Int.not_le.mpr h, ite_false]
  exact ⟨hp.2.1,hp.2.2.1⟩

def dispatch (e : Env) (oracle : Key) (lookup : Derive) (ix : Bytes) (xs : List Raw) :
    Option (List Raw × List Bytes) := do
  match xs with
  | [g,p,d,m,st,a,sys] =>
    guard (ix.length == 10 && ix.take 8 == [57,4,168,117,28,100,123,236] &&
      payer g sys && authority e g p && domain e d && market e d m && state e m st)
    return ([g,p,d,m,st,← initRisk e d m st a (read ix 8 2),sys],[])
  | [g,p,d,m,st,a,f,x,sys] =>
    guard (ix.take 8 == [242,17,236,72,101,254,45,232] && payer g sys &&
      authority e g p && domain e d && market e d m && state e m st && risk e d m a)
    let (r,b,c) ← initFund e m st a f x ix
    return ([g,p,d,m,st,r,b,c,sys],[])
  | d :: m :: st :: a :: rest =>
    guard (domain e d && market e d m && state e m st && risk e d m a && a.account.writable)
    match rest with
    | [f] =>
      guard (ix.take 8 == [96,255,218,190,227,253,105,8] && byte a 10 == 1)
      let (r,ev) ← refresh e oracle lookup m st a f
      return ([d,m,st,r,f],[ev])
    | [fund,f] =>
      guard (ix.take 8 == [22,153,241,216,30,226,147,204] && byte a 10 == 2 &&
        funding e m fund && fund.account.writable)
      let (r,ev) ← refresh e oracle lookup m st a f
      return ([d,m,st,r,retain e r fund,f],[ev])
    | _ => none
  | _ => none

/-- Borsh consumes the declared argument tuple. A truncated vector stays
short, so the setup guard still rejects it. The full signed instruction
remains available to the receiver lookup in the serialized program. -/
def arguments (ix : Bytes) : Bytes :=
  if ix.take 8 = [57,4,168,117,28,100,123,236] then ix.take 10
  else if ix.take 8 = [242,17,236,72,101,254,45,232] then
    ix.take (33 + 4 * read ix 29 4)
  else ix

end Venue.Observation
