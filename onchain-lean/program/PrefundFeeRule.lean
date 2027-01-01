import PrefundFee
import FeeOpenRule

namespace Program.PrefundFeeRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (selected distinct header fresh seeds marketSeeds cost created shard)

def charge (rt : StartRule.Runtime) (d : Row) := cost rt - d.funds.toNat

abbrev unused (d : Row) :=
  d.raw.account.program = 0 ∧ d.raw.data = [] ∧ d.raw.executable = false

abbrev system (sys : Row) := sys.raw.account.key = 0 ∧ sys.raw.executable = true

abbrev eligible (d sys : Row) :=
  if d.funds = 0 then fresh d sys else d.raw.account.writable = true ∧ system sys

/-- A positive balance reaches System even for an occupied destination.
The allocation is still required for success. -/
def proposed (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) : Option UInt8 := do
  guard (selected msg ∧ distinct a b d sys ∧ header rt a b ∧ eligible d sys)
  let (addr,bump) ← rt.find (seeds b.raw msg)
  guard (addr = d.raw.account.key)
  return bump

def called (rt : StartRule.Runtime) (msg : Bytes) : List Row → Bool
  | a::b::d::sys::_ => (proposed rt msg a b d sys).isSome
  | _ => false

def result (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) (bump : UInt8) : List Row :=
  let dst := {d.raw with account := {d.raw.account with program := rt.env.program}, data := created b.raw msg bump}
  [{a with funds := UInt64.ofNat (a.funds.toNat-charge rt d)},b,⟨dst,UInt64.ofNat (charge rt d + d.funds.toNat)⟩,sys]

abbrev shard (msg : Bytes) : UInt8 := msg[8]?.getD 0

abbrev permitted (rt : StartRule.Runtime) (msg : Bytes) (a b d : Row) :=
  unused d ∧ charge rt d ≤ a.funds.toNat ∧ rt.env.derive (marketSeeds b.raw) = some b.raw.account.key ∧
  byte b.raw 8 = 7 ∧ shard msg < 4

def attempt (rt : StartRule.Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let [a,b,d,sys] := rows | none
  let bump ← proposed rt msg a b d sys
  guard (permitted rt msg a b d)
  return result rt msg a b d sys bump

def commit (rt : StartRule.Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let out ← attempt rt msg rows
  let a::_ := out | none
  let old::_ := rows | none
  if a.funds = old.funds ∨ a.funds = 0 ∨ 128 * rt.rate ≤ a.funds.toNat then some out else none

end Program.PrefundFeeRule
