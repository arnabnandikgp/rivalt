import BackstopRelease
import BackstopExitRule
import LaneEndAfterPay

namespace Program.BackstopReleaseRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)

structure Fixed where
  owner : Row
  margin : Row
  capacity : Row
  position : Row
  membership : Row
  budget : Row

def Fixed.notice (f : Fixed) : BackstopExitRule.Fixed := ⟨f.owner,f.margin,f.capacity⟩

def Fixed.list (f : Fixed) (tail : List Row) :=
  f.owner::f.margin::f.capacity::f.position::f.membership::f.budget::tail

def selector : Bytes := [68,87,248,89,230,41,175,58]
abbrev selected (msg : Bytes) := 8 ≤ msg.length ∧ msg.take 8 = selector

abbrev distinct (rows : List Row) := (rows.map (·.raw.account.key)).Nodup

open BackstopExitRule (record)
abbrev header (rt : Runtime) (f : Fixed) :=
  BackstopExitRule.header rt f.notice ∧ f.margin.raw.account.writable = true ∧
  record rt f.position 157 LaneEndWire.isoTag ∧ f.position.raw.account.writable = true ∧
  record rt f.membership 124 [133,201,182,206,224,111,45,168] ∧
  record rt f.budget 76 LaneEndWire.budgetTag ∧ f.budget.raw.account.writable = true

def market (f : Fixed) := field f.capacity.raw 74 4
def isoSeeds (f : Fixed) : List Bytes :=
  [[105,115,111],asBytes f.margin.raw.account.key,market f,[0,0],[byte f.position.raw 9]]
def execSeeds (f : Fixed) : List Bytes :=
  [[101,120,101,99],asBytes f.position.raw.account.key,[byte f.membership.raw 9]]
def budgetSeeds (f : Fixed) : List Bytes :=
  [[101,120,112,111,115,117,114,101,95,99,97,112],market f,[0,0],[byte f.budget.raw 9]]

abbrev linked (m c a : Raw) :=
  key a 10 = m.account.key ∧ byte a 8 = 7 ∧ byte a 44 = 0 ∧
  read a.data 53 4 = read c.data 74 4 ∧ read a.data 42 2 = 0

abbrev membership (m c p r : Raw) :=
  key r 10 = p.account.key ∧ key r 42 = key m 10 ∧ byte r 8 = 7 ∧
  byte r 74 = 0 ∧ read r.data 75 4 = read c.data 74 4 ∧ byte r 81 = 0

abbrev authentic (rt : Runtime) (f : Fixed) :=
  BackstopExitRule.authentic rt f.notice ∧ key f.capacity.raw 42 = f.position.raw.account.key ∧
  rt.env.derive (isoSeeds f) = some f.position.raw.account.key ∧
  linked f.margin.raw f.capacity.raw f.position.raw ∧
  rt.env.derive (execSeeds f) = some f.membership.raw.account.key ∧
  membership f.margin.raw f.capacity.raw f.position.raw f.membership.raw ∧
  rt.env.derive (budgetSeeds f) = some f.budget.raw.account.key ∧ byte f.budget.raw 8 = 7

abbrev maturity (c : Raw) := (word c 110).toBitVec.toInt

/-- A zero financial position is well formed without any price assumption.
Only a nonzero fraction additionally requires Slot.clear and shard zero. -/
abbrev eligible (now : Int) (c a : Raw) :=
  0 < maturity c ∧ maturity c ≤ now ∧ read a.data 57 8 = 0 ∧
  read a.data 65 16 = 0 ∧ read a.data 81 16 = 0 ∧ read a.data 97 16 = 0 ∧
  read a.data 113 16 = 0 ∧ read c.data 86 8 = 0 ∧ read a.data 137 8 = 0 ∧
  (read a.data 149 8 = 0 ∨ read a.data 145 4 = 0)

def approved (rt : Runtime) (msg : Bytes) (f : Fixed) (tail : List Row) :=
  selected msg ∧ distinct (f.list tail) ∧ header rt f ∧ authentic rt f ∧
  tail.length ≤ 64 ∧ eligible rt.now f.capacity.raw f.position.raw

def env (rt : Runtime) : FirmRule.Env := ⟨rt.env.program,rt.env.derive,0,0⟩

def choice (rt : Runtime) (f : Fixed) (tail : List Row) : Option Extra := do
  guard (read f.position.raw.data 149 8 = 0 ∨ read f.margin.raw.data 80 2 = 0)
  LaneEndWitness.read (env rt) rt.env.derive f.margin.raw f.position.raw (tail.map (·.raw))

/-- The caller establishes active, open and flat independently. Reuse the
capital arithmetic only. The maker-specific session, order and depth fields
have no effect on an admitted backstop. -/
def state (f : Fixed) (z : Extra) : State :=
  {active := 1, closed := false, session := 0, reservedBase := 0,
   lots := 0, basis := 0, checkpoint := 0, trading := 0, funding := 0,
   reservedCash := 0, orders := 0, shard := 0,
   assigned := read f.budget.raw.data 60 8, baseLimit := read f.capacity.raw.data 78 8,
   budgetSeq := read f.budget.raw.data 68 8, children := read f.margin.raw.data 99 2,
   generation := read f.position.raw.data 129 8, marginSeq := read f.margin.raw.data 101 8,
   depthEpoch := 0, laneSeq := read f.capacity.raw.data 119 8,
   money := ⟨read f.margin.raw.data 83 8,read f.position.raw.data 45 8,
     read f.position.raw.data 149 8,z.prior,z.sequence,z.ledger⟩}

def writeCap (c : Raw) (y : State) := LaneEndWire.set (LaneEndWire.set c 118 1 0) 119 8 y.laneSeq

def outputs (f : Fixed) (tail : List Row) (z : Extra) (y : State) : List Row :=
  f.owner::{f.margin with raw := LaneEndWire.writeMargin f.margin.raw y}::
    {f.capacity with raw := writeCap f.capacity.raw y}::
    {f.position with raw := LaneEndWire.writePos f.position.raw y}::f.membership::
    {f.budget with raw := LaneEndWire.writeBudget f.budget.raw y}::
    tail.map (fun a => {a with raw := LaneEndWitness.write z y a.raw})

def published (f : Fixed) (y : State) :=
  BackstopExitRule.event (LaneEndWire.writeMargin f.margin.raw y).data
    (writeCap f.capacity.raw y).data (asBytes f.capacity.raw.account.key)

def events (slot : UInt64) (f : Fixed) (x y : State) : List Bytes :=
  (if x.money.fraction = 0 then [] else [LaneEndEvents.residual f.margin.raw f.position.raw x y]) ++
  (if x.money.lane = 0 then [] else [LaneEndEvents.moved slot f.margin.raw f.position.raw x y]) ++
  [published f y]

instance (rt : Runtime) (f : Fixed) : Decidable (header rt f) := by
  unfold header
  infer_instance

instance (rt : Runtime) (f : Fixed) : Decidable (authentic rt f) := by
  unfold authentic
  infer_instance

instance (rt : Runtime) (msg : Bytes) (f : Fixed) (tail : List Row) :
    Decidable (approved rt msg f tail) := by
  unfold approved
  infer_instance

def attempt (rt : Runtime) (slot : UInt64) (msg : Bytes) (rows : List Row) :
    Option (List Row) × List Bytes := Id.run do
  let o::m::c::p::r::b::tail := rows | return (none,[])
  let f : Fixed := ⟨o,m,c,p,r,b⟩
  unless approved rt msg f tail do return (none,[])
  let some z := choice rt f tail | return (none,[])
  let x := state f z
  let some y := settle x false |
    return (none,if x.money.fraction = 0 then []
      else LaneEndAfterPay.pending f.margin.raw f.position.raw x false)
  return (some (outputs f tail z y),events slot f x y)

end Program.BackstopReleaseRule
