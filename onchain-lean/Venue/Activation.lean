import Venue.Observation

/-! Local activation requires all four counter witnesses in any order.
Writable privilege union is allowed on these read-only witnesses. -/
namespace Venue.Activation
open Wire CashAccounts CashWire Governance Creation

def counter (e : Env) (m a : Raw) (i : UInt8) :=
  let total := word a 43
  let fills := word a 51
  record e a [seed "fee_counter",asBytes m.account.key,[i]] 59 [15,201,31,208,152,158,108,30] &&
    key a 11 == m.account.key && byte a 10 == i && fills ≤ total && ((fills == 0) == (total == 0))

def counters (e : Env) (m : Raw) (xs : List Raw) :=
  decide (xs.map (·.account.key)).Nodup && xs.length == 4 &&
    (List.range 4).all (fun i => xs.any (fun x => counter e m x (UInt8.ofNat i)))

theorem counterSet (e : Env) (m : Raw) (xs : List Raw) :
    counters e m xs = true ↔ (xs.map (·.account.key)).Nodup ∧ xs.length = 4 ∧
      ∀ i, i < 4 → ∃ a ∈ xs, counter e m a (UInt8.ofNat i) := by
  simp [counters,and_assoc]

theorem distinct {e : Env} {m a : Raw} {i j : UInt8}
    (ha : counter e m a i) (hb : counter e m a j) : i = j := by
  simp [counter] at ha hb
  grind

def reserves (e : Env) (d m ins fees budget layout : Raw) :=
  let id := field m 42 4
  record e ins [seed "ins",id] 92 [136,154,147,167,3,11,151,225] &&
    key ins 10 == m.account.key && 0 < word ins 76 &&
    record e fees [seed "fee",id,zeros 2] 69 [231,187,47,162,156,68,221,219] &&
    key fees 10 == m.account.key && read fees.data 42 2 == 0 &&
    record e budget [seed "exposure_cap",id,zeros 2] 76 [40,78,157,206,244,6,41,70] &&
    key budget 10 == m.account.key && 0 < word budget 60 && word budget 60 ≤ word budget 42 &&
    Registry.layoutOK e layout && key layout 10 == d.account.key && field layout 42 4 == id

def ordinary (clock : RiskWire.Clock) (a : Raw) (rev : UInt64) :=
  let price := RiskWire.signed a.data 135 16
  let index := RiskWire.signed a.data 181 16
  (byte a 10 == 1 || byte a 10 == 2) && 0 < word a 230 && word a 169 == rev &&
    RiskWire.live clock (read a.data 119 8) (RiskWire.signed a.data 127 8) (RiskWire.signed a.data 205 8) &&
    byte a 213 == 0 && 0 < word a 214 && 0 < price && price ≤ 10^15 &&
    Portfolio.within index Portfolio.priceLimit && read a.data 179 2 < 10000 &&
    read a.data 179 2 ≤ read a.data 177 2 && read a.data 177 2 ≤ 10000

def activate (clock : RiskWire.Clock) (st a : Raw) (rev : UInt64) : Option (Raw × Raw) := do
  guard ((byte st 50 == 0 || byte st 50 == 3) && word st 42 == rev && ordinary clock a rev)
  let next ← Transfer.next rev
  let seq ← Transfer.next (word a 230)
  return ({st with data := put st.data 42 (encode 8 next.toNat ++ [2])},
    {a with data := write64 (write64 a.data 169 next) 230 seq})

theorem activate_iff {clock : RiskWire.Clock} {st a x y : Raw} {rev : UInt64} :
    activate clock st a rev = some (x,y) ↔
    (byte st 50 = 0 ∨ byte st 50 = 3) ∧ word st 42 = rev ∧ ordinary clock a rev ∧
    ∃ next seq : UInt64, next.toNat = rev.toNat + 1 ∧ seq.toNat = (word a 230).toNat + 1 ∧
      x = {st with data := put st.data 42 (encode 8 next.toNat ++ [2])} ∧
      y = {a with data := write64 (write64 a.data 169 next) 230 seq} := by
  simp [activate,guard,Option.bind_eq_some_iff,Transfer.next_iff]
  grind

def dispatch (e : Env) (ix : Bytes) (xs : List Raw) : Option (List Raw × List Bytes) := do
  guard (ix.take 8 == [170,194,140,123,123,228,130,24] && decide (16 ≤ ix.length))
  let g::p::d::m::st::a::ins::fees::budget::layout::rest := xs | none
  guard (authority e g p && domain e d && market e d m && state e m st && risk e d m a &&
    st.account.writable && a.account.writable && reserves e d m ins fees budget layout &&
    counters e m rest)
  let (s,r) ← activate e.clock st a (UInt64.ofNat (read ix 8 8))
  return (g::p::d::m::s::r::ins::fees::budget::layout::rest,[])

end Venue.Activation
