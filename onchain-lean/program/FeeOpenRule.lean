import FeeOpen
import StartRule

namespace Program.FeeOpenRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open Governance (field asBytes)

/-- Reuse the four-account creation runtime. This instruction reads
neither the clock nor invocation depth. -/
abbrev distinct := StartRule.distinct
abbrev fresh := StartRule.fresh

def selector : Bytes := [127,157,157,172,187,17,214,90]

def seeds (m : Raw) (msg : Bytes) : List Bytes :=
  [[102,101,101,95,99,111,117,110,116,101,114],asBytes m.account.key,(msg.drop 8).take 1]

def marketSeeds (m : Raw) : List Bytes :=
  [[109,97,114,107,101,116],field m 42 4,[byte m 9]]

def cost (rt : StartRule.Runtime) := 187 * rt.rate

abbrev selected (msg : Bytes) := 9 ≤ msg.length ∧ msg.take 8 = selector

abbrev header (rt : StartRule.Runtime) (a b : Row) :=
  a.raw.signer = true ∧ a.raw.account.writable = true ∧
  b.raw.account.program = rt.env.program ∧ 83 ≤ b.raw.data.length ∧
  b.raw.data.take 8 = [219,190,213,55,0,227,198,154]

/-- The receipt includes the attempted transfer even on insufficient funds. -/
def proposed (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) : Option UInt8 := do
  guard (selected msg ∧ distinct a b d sys ∧ header rt a b ∧ fresh d sys)
  let (addr,bump) ← rt.find (seeds b.raw msg)
  guard (addr = d.raw.account.key)
  return bump

def called (rt : StartRule.Runtime) (msg : Bytes) : List Row → Bool
  | a::b::d::sys::_ => (proposed rt msg a b d sys).isSome
  | _ => false

def created (m : Raw) (msg : Bytes) (bump : UInt8) : Bytes :=
  [15,201,31,208,152,158,108,30,7,bump] ++ (msg.drop 8).take 1 ++
    asBytes m.account.key ++ List.replicate 16 0

def result (rt : StartRule.Runtime) (msg : Bytes) (a b d sys : Row) (bump : UInt8) : List Row :=
  let dst := {d.raw with account := {d.raw.account with program := rt.env.program}, data := created b.raw msg bump}
  [{a with funds := UInt64.ofNat (a.funds.toNat-cost rt)},b,⟨dst,UInt64.ofNat (cost rt)⟩,sys]

abbrev shard (msg : Bytes) : UInt8 := msg[8]?.getD 0

abbrev permitted (rt : StartRule.Runtime) (msg : Bytes) (a b : Row) :=
  cost rt ≤ a.funds.toNat ∧ rt.env.derive (marketSeeds b.raw) = some b.raw.account.key ∧
  byte b.raw 8 = 7 ∧ shard msg < 4

def attempt (rt : StartRule.Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let [a,b,d,sys] := rows | none
  let bump ← proposed rt msg a b d sys
  guard (permitted rt msg a b)
  return result rt msg a b d sys bump

def commit (rt : StartRule.Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let out ← attempt rt msg rows
  let a::_ := out | none
  if a.funds = 0 ∨ 128 * rt.rate ≤ a.funds.toNat then some out else none

end Program.FeeOpenRule
