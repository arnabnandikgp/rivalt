import JournalOpen
import StartRights

namespace Program.JournalOpenRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (asBytes field)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

structure Fixed where
  gov : Row
  cfg : Row
  dom : Row
  market : Row
  insurance : Row
  journal : Row
  sys : Row

def Fixed.list (f : Fixed) (tail : List Row := []) :=
  f.gov::f.cfg::f.dom::f.market::f.insurance::f.journal::f.sys::tail

def selector : Bytes := [245,139,60,184,102,31,102,245]
abbrev selected (msg : Bytes) := 8 ≤ msg.length ∧ msg.take 8 = selector

def seeds (f : Fixed) : List Bytes :=
  [[105,110,115,95,106,111,117,114,110,97,108],asBytes f.dom.raw.account.key,
    field f.market.raw 42 4,[0,0]]

def distinct (f : Fixed) := (List.range 7).all fun i =>
  (List.range i).all fun j => OrderInput.name (f.list []) j != OrderInput.name (f.list []) i

abbrev record (rt : Runtime) (a : Row) (width : Nat) (disc : Bytes) :=
  a.raw.account.program = rt.env.program ∧ width ≤ a.raw.data.length ∧ a.raw.data.take 8 = disc

abbrev header (rt : Runtime) (f : Fixed) :=
  f.gov.raw.signer = true ∧ f.gov.raw.account.writable = true ∧
  record rt f.cfg 42 [45,39,101,43,115,72,131,40] ∧
  record rt f.dom 82 [167,191,231,63,146,41,115,27] ∧
  record rt f.market 83 [219,190,213,55,0,227,198,154] ∧
  record rt f.insurance 92 [136,154,147,167,3,11,151,225] ∧ f.sys.raw.account.key = 0 ∧
  f.sys.raw.executable = true

def cost (rt : Runtime) := 332 * rt.rate

def charge (rt : Runtime) (f : Fixed) := cost rt - f.journal.funds.toNat

abbrev vacant (f : Fixed) :=
  f.journal.raw.account.program = 0 ∧ f.journal.raw.data = [] ∧ f.journal.raw.executable = false

abbrev reachable (f : Fixed) :=
  f.journal.raw.account.writable = true ∧ (f.journal.funds ≠ 0 ∨ vacant f)

/-- A positive balance may reach System even if Allocate then refuses. -/
def asked (rt : Runtime) (msg : Bytes) (f : Fixed) : Option UInt8 := do
  guard (selected msg ∧ distinct f = true ∧ header rt f ∧ reachable f)
  let (addr,b) ← rt.find (seeds f)
  guard (addr = f.journal.raw.account.key)
  return b

def proposed (rt : Runtime) (msg : Bytes) (f : Fixed) : Option UInt8 :=
  if vacant f then asked rt msg f else none

def called (rt : Runtime) (msg : Bytes) : List Row → Bool
  | g::c::d::m::i::y::z::_ => (asked rt msg ⟨g,c,d,m,i,y,z⟩).isSome
  | _ => false

def config (a : Raw) : List Bytes := [[99,102,103],[byte a 9]]
def domain (a : Raw) : List Bytes := [[100,111,109,97,105,110],field a 10 2,[byte a 9]]
def market (a : Raw) : List Bytes := [[109,97,114,107,101,116],field a 42 4,[byte a 9]]
def insurance (m i : Raw) : List Bytes := [[105,110,115],field m 42 4,[byte i 9]]

abbrev tied (a b : Row) := key a.raw 10 = b.raw.account.key ∧ byte a.raw 8 = 7
abbrev parents (rt : Runtime) (f : Fixed) :=
  (rt.env.derive (config f.cfg.raw) = some f.cfg.raw.account.key ∧ tied f.cfg f.gov) ∧
  (rt.env.derive (domain f.dom.raw) = some f.dom.raw.account.key ∧ byte f.dom.raw 8 = 7) ∧
  (rt.env.derive (market f.market.raw) = some f.market.raw.account.key ∧ tied f.market f.dom) ∧
  (rt.env.derive (insurance f.market.raw f.insurance.raw) =
    some f.insurance.raw.account.key ∧ tied f.insurance f.market)

abbrev allowed (msg : Bytes) := 16 ≤ msg.length ∧ Wire.read msg 8 8 ≤ 1000000000000000
abbrev permitted (rt : Runtime) (msg : Bytes) (f : Fixed) :=
  charge rt f ≤ f.gov.funds.toNat ∧ parents rt f ∧ allowed msg

def created (f : Fixed) (msg : Bytes) (b : UInt8) : Bytes :=
  [242,27,62,93,203,176,187,148,7,b] ++ asBytes f.dom.raw.account.key ++
    asBytes f.market.raw.account.key ++ asBytes f.insurance.raw.account.key ++ [0,0] ++
    (msg.drop 8).take 8 ++ List.replicate 88 0

def result (rt : Runtime) (msg : Bytes) (f : Fixed) (b : UInt8) : List Row :=
  [{f.gov with funds := UInt64.ofNat (f.gov.funds.toNat-charge rt f)},f.cfg,f.dom,f.market,f.insurance,
    ⟨{f.journal.raw with account := {f.journal.raw.account with program := rt.env.program}, data := created f msg b},UInt64.ofNat (charge rt f + f.journal.funds.toNat)⟩,f.sys]

def attempt (rt : Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let [g,c,d,m,i,y,z] := rows | none
  let f : Fixed := ⟨g,c,d,m,i,y,z⟩
  let b ← proposed rt msg f
  guard (permitted rt msg f)
  return result rt msg f b

def commit (rt : Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let out ← attempt rt msg rows
  let g::_ := out | none
  let prior::_ := rows | none
  if g.funds.toNat = prior.funds.toNat ∨ g.funds.toNat = 0 ∨ 128 * rt.rate ≤ g.funds.toNat then some out else none

end Program.JournalOpenRule
