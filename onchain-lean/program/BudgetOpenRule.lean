import BudgetOpenWire
import StartRights

namespace Program.BudgetOpenRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime fresh)
open AccountView (dataPtr keyPtr ownerPtr)
open Governance (asBytes field)
open CollectSequence (bind refused)
open BankWire (message)
open OwnerPair (program)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

structure Fixed where
  gov : Row
  cfg : Row
  market : Row
  budget : Row
  sys : Row

def Fixed.list (f : Fixed) (tail : List Row := []) :=
  f.gov::f.cfg::f.market::f.budget::f.sys::tail

def selector : Bytes := BudgetOpenWire.tag
abbrev selected (msg : Bytes) := 8 ≤ msg.length ∧ msg.take 8 = selector

def seeds (f : Fixed) : List Bytes :=
  [Creation.seed "exposure_cap",field f.market.raw 42 4,[0,0]]

def distinct (f : Fixed) := (List.range 5).all fun i =>
  (List.range i).all fun j => OrderInput.name (f.list []) j != OrderInput.name (f.list []) i

abbrev record (rt : Runtime) (a : Row) (width : Nat) (disc : Bytes) :=
  a.raw.account.program = rt.env.program ∧ width ≤ a.raw.data.length ∧ a.raw.data.take 8 = disc

abbrev header (rt : Runtime) (f : Fixed) :=
  f.gov.raw.signer = true ∧ f.gov.raw.account.writable = true ∧
  record rt f.cfg 42 [45,39,101,43,115,72,131,40] ∧
  record rt f.market 83 [219,190,213,55,0,227,198,154] ∧
  f.sys.raw.account.key = 0 ∧ f.sys.raw.executable = true

def cost (rt : Runtime) := 204 * rt.rate

def charge (rt : Runtime) (f : Fixed) := cost rt - f.budget.funds.toNat

abbrev vacant (d : Row) :=
  d.raw.account.program = 0 ∧ d.raw.data = [] ∧ d.raw.executable = false

/-- A destination with lamports reaches Allocate even when occupied.
An empty unfunded destination must be vacant before CreateAccount. -/
abbrev candidate (f : Fixed) :=
  f.budget.raw.account.writable = true ∧ (f.budget.funds = 0 → vacant f.budget)

def proposed (rt : Runtime) (msg : Bytes) (f : Fixed) : Option UInt8 := do
  guard (selected msg ∧ distinct f = true ∧ header rt f ∧ candidate f)
  let (addr,b) ← rt.find (seeds f)
  guard (addr = f.budget.raw.account.key)
  return b

def called (rt : Runtime) (msg : Bytes) : List Row → Bool
  | g::c::m::y::z::_ => (proposed rt msg ⟨g,c,m,y,z⟩).isSome
  | _ => false

def config (a : Raw) : List Bytes := [[99,102,103],[byte a 9]]
def market (a : Raw) : List Bytes := [[109,97,114,107,101,116],field a 42 4,[byte a 9]]

abbrev tied (a b : Row) := key a.raw 10 = b.raw.account.key ∧ byte a.raw 8 = 7
abbrev parents (rt : Runtime) (f : Fixed) :=
  (rt.env.derive (config f.cfg.raw) = some f.cfg.raw.account.key ∧ tied f.cfg f.gov) ∧
  (rt.env.derive (market f.market.raw) = some f.market.raw.account.key ∧ byte f.market.raw 8 = 7)

abbrev allowed (msg : Bytes) := 18 ≤ msg.length ∧ 0 < Wire.read msg 8 8 ∧ Wire.read msg 16 2 ≤ 10000
abbrev permitted (rt : Runtime) (msg : Bytes) (f : Fixed) :=
  charge rt f ≤ f.gov.funds.toNat ∧ vacant f.budget ∧ parents rt f ∧ allowed msg

def created (f : Fixed) (msg : Bytes) (b : UInt8) : Bytes :=
  [40,78,157,206,244,6,41,70,7,b] ++ asBytes f.market.raw.account.key ++
    (msg.drop 8).take 10 ++ encode 8 1 ++ encode 8 0 ++ encode 8 1

def result (rt : Runtime) (msg : Bytes) (f : Fixed) (b : UInt8) : List Row :=
  [{f.gov with funds := UInt64.ofNat (f.gov.funds.toNat-charge rt f)},f.cfg,f.market,
    ⟨{f.budget.raw with account := {f.budget.raw.account with program := rt.env.program}, data := created f msg b},UInt64.ofNat (f.budget.funds.toNat + charge rt f)⟩,f.sys]

def attempt (rt : Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let [g,c,m,y,z] := rows | none
  let f : Fixed := ⟨g,c,m,y,z⟩
  let b ← proposed rt msg f
  guard (permitted rt msg f)
  return result rt msg f b

def commit (rt : Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let out ← attempt rt msg rows
  let old::_ := rows | none
  let g::_ := out | none
  if g.funds = old.funds ∨ g.funds = 0 ∨ 128 * rt.rate ≤ g.funds.toNat then some out else none

end Program.BudgetOpenRule
