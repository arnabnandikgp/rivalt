import CohortCloseSettlement

namespace Program.CohortCloseDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (field asBytes)
open SweepFeesRule (environment withData)
open MarketReservesRule (typed)
open AdlPermitRule (linked pda current address)
open ReceiptFinalHistorical (atoms amount scale cap)
open FlatDefaultRule (advances advance)
open CohortCloseCreateRule (Permit receiptSeeds progressSeeds)
open CohortCloseRule
variable {rt : Runtime} {b : Bundle} {msg : Bytes} {slot : Ptr} {rows : List Row}
open Venue.Tick (Member Cell Location)
open Rivalt.Risk (Leg claim)
open Portfolio (quantum)
open Cross (enc)
open CohortClosePlan

open CohortCloseLane (migration membershipEvent receiverRows)
open CohortCloseSettlement (backing room counters event booked)
open MarketReservesRule (created)

abbrev initialState (rt : Runtime) (msg : Bytes) (b : Bundle) :=
  selected msg ∧ distinct (b.list []) = true ∧ header rt b ∧ parents rt b

abbrev afterRent (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) (tail : List Row) :=
  receiver rt b ∧ 84 ≤ msg.length ∧ 1 ≤ tail.length ∧ tail.length ≤ 3 ∧
  distinct (b.list tail) = true ∧ layout msg b ∧ permitted rt slot b

def start (rt : Runtime) (b : Bundle) (msg : Bytes) (slot : Ptr)
    (cell : Cell) (rb gb : UInt8) : Bundle :=
  {b with
    payer := {b.payer with funds := UInt64.ofNat (b.payer.funds.toNat - CohortCloseCreateRule.total rt b.posts)}
    r := created rt b.r rt.env.program 370 (receiptBytes b msg slot cell rb)
    g := created rt b.g rt.env.program 103 (progressBytes b (quote b msg cell) cell gb)}

structure Plan where
  rb : UInt8
  gb : UInt8
  source : Row
  cell : Cell

abbrev admitted (rt : Runtime) (msg : Bytes) (b : Bundle) (slot : Ptr) (p : Plan) :=
  let y := start rt b msg slot p.cell p.rb p.gb
  let k := quote b msg p.cell
  address p.source = (msg.drop 8).take 32 ∧ fresh msg b p.cell ∧
  (origin msg).side = (if p.cell.q < 0 then 1 else 0) ∧
  0 ≤ p.cell.cash ∧ p.cell.cash < 2^127 ∧
  k.claims ≤ cap*scale ∧ k.loss ≤ cap*scale ∧
  ReceiptFinalHistorical.active y.r y.g ∧
  k.draw ≤ FlatDefaultRule.funded b.cash ∧ FlatDefaultRule.funded b.cash ≤ cap ∧
  receiverOK b p.cell.q ∧ marker b ∧ advances b.ex 108 ∧ backing b p.cell k

def destinations (rt : Runtime) (b : Bundle) (p : Plan) (tail : List Row) :=
  [CohortCloseLane.before b,CohortCloseLane.after b p.cell].filterMap (fun x => x.map Prod.fst) |>.mapM
    (fun loc => do
      let (page,_) ← CohortCloseLane.found rt b tail (shard b) loc
      return page.raw.account.key)

def referenced (rt : Runtime) (b : Bundle) (p : Plan) (tail : List Row) : Bool :=
  match destinations rt b p tail with
  | some keys => tail.all (fun x => (p.source.raw.account.key::keys).contains x.raw.account.key)
  | none => false

set_option synthInstance.maxSize 16384 in
instance (rt : Runtime) (b : Bundle) (msg : Bytes) (slot : Ptr) (p : Plan) :
    Decidable (admitted rt msg b slot p) := by unfold admitted;infer_instance

instance (rt : Runtime) (msg : Bytes) (b : CohortCloseCreateRule.Roles) (rb gb : UInt8) :
    Decidable (Permit rt msg b rb gb) := by unfold Permit;infer_instance

set_option synthInstance.maxSize 16384 in
def offered (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) (tail : List Row) :
    Option Plan := do
  guard (initialState rt msg b)
  let (_,rb) ← rt.find (receiptSeeds b.posts msg)
  let (_,gb) ← rt.find (progressSeeds b.posts)
  guard (Permit rt msg b.posts rb gb)
  guard (afterRent rt slot msg b tail)
  let (src,cell) ← CohortCloseLane.found rt b tail (Wire.read msg 40 2) (origin msg)
  let p : Plan := ⟨rb,gb,src,cell⟩
  guard (admitted rt msg b slot p ∧ referenced rt b p tail = true)
  return p

def result (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) (p : Plan) (gen : Nat) :=
  let opened := start rt b msg slot p.cell p.rb p.gb
  let funded := booked opened p.cell (quote b msg p.cell)
  receiverRows funded p.cell gen

def events (b : Bundle) (msg : Bytes) (p : Plan) (generation : Nat) :=
  [event b msg p.cell (quote b msg p.cell),membershipEvent b p.cell generation]

def finish (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) (tail : List Row) (p : Plan) :
    Option (List Row × List Bytes) := do
  guard (room b p.cell (quote b msg p.cell))
  let (post,gen) ← migration rt b msg tail p.source p.cell
  guard (counters b p.cell)
  return ((result rt slot msg b p gen).list post,events b msg p gen)

def attempt (rt : Runtime) (slot : Ptr) (msg : Bytes) (rows : List Row) :
    Option (List Row × List Bytes) := do
  let (b,tail) ← CohortCloseRule.parse rows
  let p ← offered rt slot msg b tail
  finish rt slot msg b tail p

end Program.CohortCloseDecision
