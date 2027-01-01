import AdlPermitRule
import CancelHealth
import CollectRates

namespace Program.CrossDeficitRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)

structure Bundle where
  d : Row
  ma : Row
  s : Row

def rows (b : Bundle) (rest : List Row) := b.d::b.ma::b.s::rest
def selector : Bytes := [187,176,128,49,238,213,109,44]
abbrev selected (ix : Bytes) := 24 ≤ ix.length ∧ ix.take 8 = selector

def count (b : Bundle) := Wire.read b.ma.raw.data 150 4
def prior (b : Bundle) := Wire.read b.s.raw.data 99 4
def held (b : Bundle) :=
  (List.range (prior b)).map fun i => Wire.read b.s.raw.data (103+4*i) 4

abbrev header (rt : Runtime) (b : Bundle) :=
  typed rt b.d 82 [167,191,231,63,146,41,115,27] ∧
  typed rt b.ma 162 (encode 8 0x30a1c450c38e1198) ∧
  162 + 96*count b ≤ b.ma.raw.data.length ∧
  typed rt b.s 103 (encode 8 0x6fbce88b6dae3640) ∧
  byte b.s.raw 98 ≤ 1 ∧ 103 + 4*prior b ≤ b.s.raw.data.length ∧
  b.ma.raw.account.writable = true ∧ b.s.raw.account.writable = true

def did (b : Bundle) := field b.d.raw 10 2
def sessionSeeds (b : Bundle) := [Creation.seed "liq_session",address b.ma,field b.s.raw 74 8]

abbrev parents (rt : Runtime) (b : Bundle) :=
  pda rt b.d [Creation.seed "domain",did b] ∧ current b.d ∧
  rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧
  linked b.ma b.d 10 ∧ current b.ma ∧ byte b.ma.raw 78 = 1 ∧ byte b.ma.raw 79 = 0 ∧
  Wire.read b.ma.raw.data 80 2 = 0 ∧ byte b.ma.raw 82 = 0 ∧
  pda rt b.s (sessionSeeds b) ∧ linked b.s b.d 10 ∧ linked b.s b.ma 42 ∧
  current b.s ∧ byte b.s.raw 98 = 0 ∧ word b.s.raw 74 ≠ 0 ∧
  word b.ma.raw (154+96*count b) = word b.s.raw 74

abbrev guardStep (b : Bundle) (ix : Bytes) :=
  (word b.s.raw 90).toNat = Wire.read ix 8 8 ∧ (word b.ma.raw 101).toNat = Wire.read ix 16 8

def reserved (b : Bundle) :=
  ((List.range (count b)).map (fun i => (word b.ma.raw (238+96*i)).toNat)).sum

/-- The two writable parents must be distinct from every remaining row.
The domain may recur once in the remaining list. An unused domain is refused
only when the witness mask is checked, after any attempted gate events. -/
abbrev distinct (b : Bundle) (rest : List Row) :=
  ([b.d,b.ma,b.s].map (·.raw.account.key)).Nodup ∧
  ((b.ma::b.s::rest).map (·.raw.account.key)).Nodup

abbrev ready (rt : Runtime) (b : Bundle) (ix : Bytes) (rest : List Row) :=
  selected ix ∧ distinct b rest ∧
  header rt b ∧ parents rt b ∧ rest.length ≤ 64 ∧ guardStep b ix ∧
  count b ≤ 16 ∧ reserved b = (word b.ma.raw 91).toNat

structure Item where
  state : Row
  risk : Row
  leg : Portfolio.Row

def mid (x : Item) := x.leg.market.toNat
def claim (x : Item) := CancelHealth.claim x.leg
def trading (x : Item) := x.leg.leg.trading + min (x.leg.leg.q*x.leg.price-x.leg.leg.basis) 0
def debt (x : Item) := (-(trading x + Portfolio.pending x.leg)).toNat

abbrev validWitness (rt : Runtime) (r : Row) (n : Nat) (tag : Nat) :=
  r.raw.account.program = rt.env.program ∧ r.raw.executable = false ∧
  r.raw.data.length = n ∧ r.raw.data.take 8 = encode 8 tag

def lookup (rest : List Row) (k : Key) := rest.find? (·.raw.account.key == k)
def market (b : Bundle) (i : Nat) := field b.ma.raw (154+96*i) 4

abbrev quote (rt : Runtime) (slot : UInt64) (b : Bundle) (i : Nat)
    (key : Key) (st risk : Row) :=
  validWitness rt st 51 0xc2a4605fd77b7d00 ∧ validWitness rt risk 243 0x0daa795200b17e82 ∧
  byte risk.raw 242 ≤ 1 ∧ current st ∧ CashWire.key st.raw 10 = key ∧
  linked risk b.d 11 ∧ CashWire.key risk.raw 43 = key ∧ field risk.raw 75 4 = market b i ∧
  TradeDecision.outcome st.raw risk.raw slot.toNat rt.now = none ∧
  Portfolio.validLeg (RiskWire.readLeg b.ma.raw i) = true

def load (rt : Runtime) (slot : UInt64) (b : Bundle) (rest : List Row) (i : Nat) : Option Item := do
  let id := market b i
  let (k,_) ← rt.find [Creation.seed "market",id]
  let (sk,_) ← rt.find [Creation.seed "mstate",id]
  let (rk,_) ← rt.find [Creation.seed "risk_snap",did b,id]
  let st ← lookup rest sk
  let risk ← lookup rest rk
  guard (quote rt slot b i k st risk)
  return ⟨st,risk,CollectRates.row b.ma.raw risk.raw i⟩

def equity (b : Bundle) (xs : List Item) :=
  CancelHealth.equity (word b.ma.raw 83).toNat (xs.map (·.leg))
def surplus (b : Bundle) (xs : List Item) :=
  equity b xs * 10000 - (xs.map (fun x => CancelHealth.maintenance x.leg)).sum
def used (xs : List Item) :=
  xs.flatMap fun x => [x.state.raw.account.key,x.risk.raw.account.key]

abbrev admissible (b : Bundle) (xs : List Item) :=
  (word b.ma.raw 83).toNat ≤ 10^15 ∧ word b.ma.raw 91 ≤ word b.ma.raw 83 ∧
  (xs.map mid).Pairwise (· < ·) ∧ equity b xs < 0 ∧ prior b ≤ 16

def inspect (rt : Runtime) (slot : UInt64) (ix : Bytes) (b : Bundle) (rest : List Row) :
    Option (List Item) := do
  guard (ready rt b ix rest)
  let xs ← (List.range (count b)).mapM (load rt slot b rest)
  guard (admissible b xs)
  return xs

end Program.CrossDeficitRule
