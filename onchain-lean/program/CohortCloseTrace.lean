import CohortCloseDecision

namespace Program.CohortCloseTrace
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

open CohortCloseDecision (Plan initialState offered)
open MarketReservesRule (price vacant)

structure Call where
  program : Key
  accounts : List Key
  data : Bytes

/-- A fresh account is created with its rent in a single call. A funded
destination may require a top-up before allocation and assignment. -/
def allocate (rt : Runtime) (payer dst : Row) (size : Nat) (balance : Nat) : List Call :=
  let due := price rt dst size
  let both := [payer.raw.account.key,dst.raw.account.key]
  let receiver := [dst.raw.account.key]
  if !dst.raw.account.writable then [] else
  if dst.funds = 0 then
    [⟨0,both,encode 4 0 ++ encode 8 due ++ encode 8 size ++ asBytes rt.env.program⟩]
  else
    let pay := if due = 0 then [] else [Call.mk 0 both (encode 4 2 ++ encode 8 due)]
    if balance < due then pay else
      let alloc := pay ++ [Call.mk 0 receiver (encode 4 8 ++ encode 8 size)]
      if vacant dst then alloc ++ [Call.mk 0 receiver (encode 4 1 ++ asBytes rt.env.program)]
      else alloc

set_option synthInstance.maxSize 16384 in
def rent (rt : Runtime) (msg : Bytes) (b : Bundle) : List Call :=
  if initialState rt msg b ∧ (rt.find (receiptSeeds b.posts msg)).map Prod.fst = some b.r.raw.account.key then
    let funds := b.payer.funds.toNat
    let first := allocate rt b.payer b.r 370 funds
    if vacant b.r ∧ price rt b.r 370 ≤ funds ∧
        (rt.find (progressSeeds b.posts)).map Prod.fst = some b.g.raw.account.key then
      first ++ allocate rt b.payer b.g 103 (funds-price rt b.r 370)
    else first
  else []

def transfer (b : Bundle) (draw : Nat) : Call :=
  ⟨b.tok.raw.account.key,[b.v.raw.account.key,b.mint.raw.account.key,b.w.raw.account.key,
    b.a.raw.account.key],[12] ++ encode 8 draw ++ [6]⟩

def trace (rt : Runtime) (slot : Ptr) (msg : Bytes) (rows : List Row) : List Call × List Bytes :=
  match CohortCloseRule.parse rows with
  | none => ([],[])
  | some (b,tail) =>
    let calls := rent rt msg b
    match offered rt slot msg b tail with
    | none => (calls,[])
    | some p =>
      let k := quote b msg p.cell
      let moved := if k.draw = 0 then calls else calls ++ [transfer b k.draw]
      if CohortCloseSettlement.room b p.cell k then
        let first := CohortCloseSettlement.event b msg p.cell k
        match CohortCloseLane.migration rt b msg tail p.source p.cell with
        | none => (moved,[first])
        | some (_,gen) => (moved,[first,CohortCloseLane.membershipEvent b p.cell gen])
      else (moved,[])

end Program.CohortCloseTrace
