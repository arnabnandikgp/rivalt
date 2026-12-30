import OrderStart
import OrderRights

namespace Program.StartRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row Env)
open Governance (field asBytes)

/-- The find service chooses a new order address. The margin check uses
the stored bump and the ordinary address service in env. -/
structure Runtime where
  env : Env
  find : List Bytes → Option (Key × UInt8)
  now : Int
  rate : Nat

def selector : Bytes := [205,123,72,121,143,247,233,210]

def seeds (m : Raw) (msg : Bytes) : List Bytes :=
  [[114,101,115,116,105,110,103],asBytes m.account.key,(msg.drop 8).take 8]

def marginSeeds (m : Raw) : List Bytes :=
  [[109,97,114,103,105,110],field m 42 32,field m 74 4,[byte m 9]]

def cost (rt : Runtime) := 518 * rt.rate

abbrev selected (msg : Bytes) := 16 ≤ msg.length ∧ msg.take 8 = selector

abbrev header (rt : Runtime) (a b : Row) :=
  a.raw.signer = true ∧ a.raw.account.writable = true ∧
  b.raw.account.program = rt.env.program ∧ b.raw.data.length = 1698 ∧
  b.raw.data.take 8 = [152,17,142,195,80,196,161,48] ∧ Wire.read b.raw.data 150 4 ≤ 16

abbrev live (m : Raw) := byte m 8 = 7 ∧ byte m 82 = 0 ∧ byte m 79 = 0

abbrev allowed (actor : Key) (m : Raw) (time : Int) :=
  actor = key m 42 ∨
    (actor = key m 109 ∧ byte m 149 &&& 1 = 1 ∧ time < (word m 141).toBitVec.toInt)

abbrev distinct (a b d sys : Row) :=
  [a.raw.account.key,b.raw.account.key,d.raw.account.key,sys.raw.account.key].Nodup

abbrev fresh (d sys : Row) :=
  d.funds = 0 ∧ d.raw.account.program = 0 ∧ d.raw.data = [] ∧ d.raw.executable = false ∧
  d.raw.account.writable = true ∧ sys.raw.account.key = 0 ∧ sys.raw.executable = true

/-- The receipt includes the attempted transfer even on insufficient funds. -/
def proposed (rt : Runtime) (msg : Bytes) (a b d sys : Row) : Option UInt8 := do
  guard (selected msg ∧ distinct a b d sys ∧ header rt a b ∧ fresh d sys)
  let (addr,bump) ← rt.find (seeds b.raw msg)
  guard (addr = d.raw.account.key)
  return bump

def called (rt : Runtime) (msg : Bytes) : List Row → Bool
  | a::b::d::sys::_ => (proposed rt msg a b d sys).isSome
  | _ => false

def created (m : Raw) (msg : Bytes) (bump : UInt8) : Bytes :=
  [125,151,65,43,90,207,190,104,7,bump] ++ asBytes m.account.key ++
    (msg.drop 8).take 8 ++ List.replicate 340 0

def result (rt : Runtime) (msg : Bytes) (a b d sys : Row) (bump : UInt8) : List Row :=
  [{a with funds := UInt64.ofNat (a.funds.toNat-cost rt)},b,
    ⟨{d.raw with account := {d.raw.account with program := rt.env.program}, data := created b.raw msg bump},UInt64.ofNat (cost rt)⟩,sys]

abbrev permitted (rt : Runtime) (a b : Row) :=
  cost rt ≤ a.funds.toNat ∧ rt.env.derive (marginSeeds b.raw) = some b.raw.account.key ∧
  live b.raw ∧ rt.env.height = 1 ∧ allowed a.raw.account.key b.raw rt.now ∧ byte b.raw 78 = 1

def attempt (rt : Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let [a,b,d,sys] := rows | none
  let bump ← proposed rt msg a b d sys
  guard (permitted rt a b)
  return result rt msg a b d sys bump

def commit (rt : Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let out ← attempt rt msg rows
  let a::_ := out | none
  if a.funds = 0 ∨ 128 * rt.rate ≤ a.funds.toNat then some out else none

end Program.StartRule
