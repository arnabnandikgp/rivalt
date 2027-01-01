import PackedRule

namespace Program.PackedPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (allowed live marginSeeds)
open Governance (asBytes)
open PackedRule (reconciled positionSeeds pageSeeds)

def selector : Bytes := [227,62,224,44,177,156,89,191]

def number (msg : Bytes) := msg[8]?.getD 0

abbrev selected (msg : Bytes) := 9 ≤ msg.length ∧ msg.take 8 = selector

abbrev distinct (a b c d sys : Row) :=
  [a.raw.account.key,b.raw.account.key,c.raw.account.key,d.raw.account.key,sys.raw.account.key].Nodup

abbrev header (rt : StartRule.Runtime) (a b c : Row) :=
  StartRule.header rt a b ∧ c.raw.account.program = rt.env.program ∧ c.raw.data.length = 157 ∧
    c.raw.data.take 8 = [103,169,71,192,114,182,83,62]

def cost (rt : StartRule.Runtime) := 6477 * rt.rate

def proposed (rt : StartRule.Runtime) (msg : Bytes) (a b c d sys : Row) : Option UInt8 := do
  guard (selected msg ∧ distinct a b c d sys ∧ header rt a b c ∧ StartRule.fresh d sys)
  let (dest,bump) ← rt.find (pageSeeds b.raw c.raw (number msg))
  guard (dest = d.raw.account.key)
  return bump

def called (rt : StartRule.Runtime) (msg : Bytes) : List Row → Bool
  | a::b::c::d::sys::_ => (proposed rt msg a b c d sys).isSome
  | _ => false

abbrev permitted (rt : StartRule.Runtime) (msg : Bytes) (a b c : Row) :=
  cost rt ≤ a.funds.toNat ∧ rt.env.derive (marginSeeds b.raw) = some b.raw.account.key ∧
    live b.raw ∧ byte b.raw 78 = 0 ∧
    rt.env.derive (positionSeeds b.raw c.raw) = some c.raw.account.key ∧
    key c.raw 10 = b.raw.account.key ∧ byte c.raw 8 = 7 ∧ byte c.raw 44 = 0 ∧
    rt.env.height = 1 ∧ number msg < 2 ∧ allowed a.raw.account.key b.raw rt.now

def created (a b c : Row) (msg : Bytes) (bump : UInt8) : Bytes :=
  [110,16,26,69,189,219,27,203,1,bump] ++ asBytes b.raw.account.key ++
    asBytes c.raw.account.key ++ asBytes a.raw.account.key ++
    [number msg] ++ List.replicate 6242 0

def result (rt : StartRule.Runtime) (msg : Bytes) (a b c d sys : Row) (tail : List Row)
    (bump : UInt8) : List Row :=
  {a with funds := UInt64.ofNat (a.funds.toNat-cost rt)} :: b :: c ::
    ⟨{d.raw with account := {d.raw.account with program := rt.env.program}, data := created a b c msg bump},UInt64.ofNat (cost rt)⟩ :: sys :: tail

def attempt (rt : StartRule.Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let a::b::c::d::sys::tail := rows | none
  let bump ← proposed rt msg a b c d sys
  guard (permitted rt msg a b c ∧ reconciled rt b.raw c.raw (number msg) tail)
  return result rt msg a b c d sys tail bump

def commit (rt : StartRule.Runtime) (msg : Bytes) (rows : List Row) : Option (List Row) := do
  let out ← attempt rt msg rows
  let a::_ := out | none
  if a.funds = 0 ∨ 128 * rt.rate ≤ a.funds.toNat then some out else none

end Program.PackedPlan
