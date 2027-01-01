import CohortClosePlan

namespace Program.CohortCloseLane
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

def choices (b : Bundle) (leg : Leg) : Option (Location × Member) :=
  if orders b || leg.q == 0 then none else
    let x := membership b leg
    some (Venue.Tick.atTick x (width b),x)

def before (b : Bundle) := choices b (portfolio b).leg
def after (b : Bundle) (cell : Cell) := choices b (takeover (portfolio b) cell.q)

def delta (x : Member) := enc 16 x.q ++ enc 16 x.weight ++ enc 16 x.cash

def sent (change : Option (Location × Member)) (generation : Nat) :=
  match change with
  | none => [0]
  | some (loc,x) => Venue.Tick.location loc generation ++ delta x

def found (rt : Runtime) (b : Bundle) (tail : List Row) (zone : Nat) (loc : Location) :
    Option (Row × Cell) := do
  let e := environment rt
  let k ← Venue.Tick.pageKey e b.ly.raw zone loc
  let page ← tail.find? (·.raw.account.key == k)
  guard (!page.raw.executable)
  let cell ← Venue.Tick.page e b.ly.raw zone loc page.raw
  return (page,cell)

def putCell (rest : List Row) (a : Row) (loc : Location) (cell : Cell) :=
  rest.map fun r => if r.raw.account.key == a.raw.account.key then
    {a with raw := Venue.Tick.writeCell a.raw loc cell} else r

def retired (rows : List Row) (source : Row) (msg : Bytes) (cell : Cell) :=
  putCell rows source (origin msg) ⟨⟨0,0,0⟩,0,cell.generation+1,0⟩

def depart (rt : Runtime) (b : Bundle) (xs : List Row) :
    Option (List Row × List Key) := do
  match before b with
  | none => return (xs,[])
  | some (loc,m) =>
    let (a,prior) ← found rt b xs (shard b) loc
    guard (Venue.Tick.envelope prior)
    let result ← Venue.Tick.remove prior m (atoms b.ex 100)
    guard (Venue.Tick.backed result)
    return (putCell xs a loc result,[a.raw.account.key])

def arrive (rt : Runtime) (b : Bundle) (xs : List Row) (cell : Cell) :
    Option (List Row × List Key × Nat) := do
  match after b cell with
  | none => return (xs,[],0)
  | some (loc,m) =>
    let (a,prior) ← found rt b xs (shard b) loc
    guard (Venue.Tick.envelope prior && Venue.Tick.backed prior)
    let stay := (before b).map Prod.fst == some loc
    let result ← Venue.Tick.insert prior m (atoms b.ly 56) stay
    return (putCell xs a loc result,[a.raw.account.key],result.generation)

def migration (rt : Runtime) (b : Bundle) (msg : Bytes) (tail : List Row)
    (source : Row) (cell : Cell) : Option (List Row × Nat) := do
  let (intermediate,beforeKeys) ← depart rt b (retired tail source msg cell)
  let (post,afterKeys,gen) ← arrive rt b intermediate cell
  let used := source.raw.account.key::(beforeKeys ++ afterKeys)
  guard (tail.all (fun x => used.contains x.raw.account.key))
  return (post,gen)

def location (b : Bundle) (cell : Cell) (generation : Nat) :=
  match after b cell with
  | none => [if orders b then 2 else 0] ++ Creation.zeros 26
  | some (loc,_) => Venue.Tick.location loc generation

def flip (b : Bundle) (cell : Cell) :=
  let old := (portfolio b).leg.q
  old != 0 && old.sign != (old+cell.q).sign

def edited (b : Bundle) (cell : Cell) :=
  let leg := takeover (portfolio b) cell.q
  let image := enc 8 leg.q ++ enc 16 leg.basis ++ enc 16 leg.checkpoint ++
    enc 16 leg.trading ++ enc 16 leg.funding
  let staged := put b.ip.raw.data 57 image
  if flip b cell then put staged 129 (advance b.ip 129) else staged

def membershipEvent (b : Bundle) (cell : Cell) (generation : Nat) :=
  encode 8 0x69ba7d4503072022 ++ [7] ++ b.key ++ field b.ex.raw 79 2 ++ address b.ip ++
    advance b.ex 108 ++ sent (before b) (atoms b.ex 100) ++ sent (after b cell) generation

def receiverRows (b : Bundle) (cell : Cell) (generation : Nat) : Bundle :=
  let ex := put (put (put b.ex.raw.data 81 (location b cell generation)) 108
    (advance b.ex 108)) 116 (advance b.ex 116)
  {b with
    ma := withData b.ma (put b.ma.raw.data 101 (advance b.ma 101))
    ip := withData b.ip (edited b cell)
    ex := withData b.ex ex}

end Program.CohortCloseLane
