import Venue.CashWire
import Venue.Portfolio

/-! Shared reader for MarketState and MarketRiskEntry on local-unified.
Addresses are derived by the runtime for the specific domain and market. -/
namespace Venue.RiskWire
open Wire CashAccounts CashWire

structure Clock where
  slot : Nat
  time : Int

structure Keys where
  market : Key
  state : Key
  risk : Key
  settlement : Key

abbrev Directory := UInt16 → UInt32 → Option Keys

def signed (data : Bytes) (offset size : Nat) : Int :=
  let n := read data offset size
  if 2*n < 256^size then n else (n : Int) - 256^size

def live (now : Clock) (slot : Nat) (time next : Int) : Bool :=
  slot ≤ now.slot && now.slot - slot ≤ 4000 && 0 ≤ time && time ≤ now.time &&
    now.time - time ≤ 600 && now.time < next

theorem live_iff (now : Clock) (slot : Nat) (time next : Int) :
    live now slot time next = true ↔
      slot ≤ now.slot ∧ now.slot ≤ slot + 4000 ∧ 0 ≤ time ∧ time ≤ now.time ∧
      now.time ≤ time + 600 ∧ now.time < next := by
  simp only [live, Bool.and_eq_true, decide_eq_true_eq]
  omega

def schema (r : Runtime) (a : Raw) (size : Nat) (tag : Bytes) : Bool :=
  a.account.program == r.clearing && !a.executable && a.data.length == size &&
    a.data.take 8 == tag && byte a 8 == 7

def lookup (xs : List Raw) (k : Key) := xs.find? (fun x => x.account.key == k)

theorem lookup_bound {xs : List Raw} {k : Key} {a : Raw} (h : lookup xs k = some a) :
    a ∈ xs ∧ a.account.key = k :=
  by
    unfold lookup at h
    have he := List.find?_some h
    exact ⟨List.mem_of_find?_eq_some h, beq_iff_eq.mp he⟩

def readLeg (m : Raw) (i : Nat) : Rivalt.Risk.Leg :=
  let off := 154 + 96*i
  ⟨signed m.data (off+4) 8, signed m.data (off+12) 16, signed m.data (off+44) 16,
   signed m.data (off+60) 16, signed m.data (off+28) 16⟩

def marketAt (m : Raw) (i : Nat) := UInt32.ofNat (read m.data (154 + 96*i) 4)

def load (r : Runtime) (now : Clock) (domain : Key) (xs : List Raw) (keys : Keys)
    (mid : UInt32) (leg : Rivalt.Risk.Leg) : Option Portfolio.Row := do
  let state ← lookup xs keys.state
  let risk ← lookup xs keys.risk
  guard (schema r state 51 [0,125,123,215,95,96,164,194])
  guard (schema r risk 243 [130,126,177,0,82,121,170,13])
  guard (key state 10 == keys.market && key risk 11 == domain && key risk 43 == keys.market &&
    read risk.data 75 4 == mid.toNat && byte risk 242 ≤ 1)
  guard ((byte risk 10 == 1 || byte risk 10 == 2) && 0 < word risk 230 &&
    word risk 169 == word state 42)
  guard (live now (read risk.data 119 8) (signed risk.data 127 8) (signed risk.data 205 8))
  let status := byte risk 213
  guard (status ≤ 2 && 0 < word risk 214 && (status == 0 || 0 < word risk 222))
  return ⟨mid, leg, signed risk.data 135 16 * Portfolio.quantum, signed risk.data 181 16,
    read risk.data 177 2, read risk.data 179 2⟩

theorem loaded {r : Runtime} {now : Clock} {domain : Key} {xs : List Raw} {keys : Keys}
    {mid : UInt32} {leg : Rivalt.Risk.Leg} {x : Portfolio.Row}
    (h : load r now domain xs keys mid leg = some x) :
    x.market = mid ∧ x.leg = leg ∧ ∃ state ∈ xs, ∃ risk ∈ xs,
      state.account.key = keys.state ∧ risk.account.key = keys.risk ∧
      key state 10 = keys.market ∧ key risk 11 = domain ∧ key risk 43 = keys.market ∧
      read risk.data 75 4 = mid.toNat ∧ word risk 169 = word state 42 ∧
      live now (read risk.data 119 8) (signed risk.data 127 8) (signed risk.data 205 8) ∧
      x.price = signed risk.data 135 16 * Portfolio.quantum ∧ x.index = signed risk.data 181 16 := by
  simp [load, Option.bind_eq_some_iff, guard] at h
  obtain ⟨st, hs, risk, hr, _, _, hkeys, hbind, hlive, _, rfl⟩ := h
  have hst := lookup_bound hs
  have hri := lookup_bound hr
  refine ⟨rfl, rfl, st, hst.1, risk, hri.1, hst.2, hri.2, ?_⟩
  grind

end Venue.RiskWire
