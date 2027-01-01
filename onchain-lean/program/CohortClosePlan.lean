import CohortCloseRule
import PlacementDraftRead
import CohortCloseBoundReceipt

namespace Program.CohortClosePlan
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

/-- The frozen member total and the transfer use the same authenticated snapshot. -/
def portfolio (b : Bundle) : Portfolio.Row :=
  ⟨UInt32.ofNat (Wire.read b.m.raw.data 42 4),Release.leg b.ip.raw,
    RiskWire.signed b.risk.raw.data 135 16 * quantum,
    RiskWire.signed b.risk.raw.data 181 16,
    Wire.read b.risk.raw.data 177 2,Wire.read b.risk.raw.data 179 2⟩

def takeover (x : Portfolio.Row) (q : Int) := (PlacementPreview.proposed x q x.price).leg

def initial (x : Portfolio.Row) (q : Int) : Nat :=
  ((x.leg.q+q).natAbs * x.price.toNat * x.initial.toNat + (10000*scale-1)) / (10000*scale)

def collateral (b : Bundle) := atoms b.ip 45 * scale + atoms b.ip 149
def free (b : Bundle) :=
  let x := portfolio b
  (collateral b : Int) - atoms b.ip 137 * (scale : Int) + min 0 (claim x.leg x.price x.index)

abbrev receiverOK (b : Bundle) (q : Int) :=
  Portfolio.validLeg (portfolio b).leg = true ∧
  Portfolio.validLeg (takeover (portfolio b) q) = true ∧
  0 < atoms b.c 78 ∧ atoms b.c 78 ≤ 10^8 ∧
  ((portfolio b).leg.q + q).natAbs + atoms b.c 86 ≤ atoms b.c 78 ∧
  atoms b.ip 149 < scale ∧ collateral b ≤ cap*scale ∧ atoms b.ip 137 ≤ atoms b.ip 45 ∧
  ((initial (portfolio b) q + atoms b.c 94 : Nat) : Int)*scale ≤ free b

def orders (b : Bundle) := Wire.read b.ip.raw.data 145 4 != 0
def width (b : Bundle) := atoms b.ly 46
def shard (b : Bundle) := Wire.read b.ex.raw.data 79 2
def membership (b : Bundle) (leg : Leg) := Venue.Tick.contribution leg (atoms b.ip 45) (atoms b.ip 149)

def currentRecord (b : Bundle) :=
  if orders b then [2] ++ Creation.zeros 26 else
    let x := membership b (portfolio b).leg
    if x.q == 0 then Creation.zeros 27
    else Venue.Tick.location (Venue.Tick.atTick x (width b)) (atoms b.ex 100)

abbrev marker (b : Bundle) :=
  shard b < Wire.read b.ly.raw.data 54 2 ∧
  (orders b = true ∨ atoms b.ip 137 = 0) ∧
  (if orders b then byte b.ex.raw 81 = 2 ∧ amount b.ex 92 = 0
   else if (portfolio b).leg.q = 0 then byte b.ex.raw 81 = 0
   else field b.ex.raw 81 27 = currentRecord b ∧ 0 < atoms b.ex 100)

structure Quote where
  equity : Int
  claims : Nat
  loss : Nat
  draw : Nat
  refund : Nat

def quote (b : Bundle) (msg : Bytes) (cell : Cell) : Quote :=
  let x := portfolio b
  let mark := x.price - x.index
  let loc := origin msg
  let lo := (loc.page*64+loc.offset) * width b * quantum
  let hi := lo + width b * quantum
  let e := cell.q * mark - cell.weight
  let upper := cell.q * (mark - if cell.q < 0 then hi else lo)
  let lower := cell.q * (mark - if cell.q < 0 then lo else hi)
  let exactBound := decide (0 ≤ lower ∨ upper ≤ 0)
  let loss := if exactBound then (-e).toNat else (-lower).toNat
  let claims := if exactBound then e.toNat else (min upper (e+loss)).toNat
  let draw := (loss+scale-1)/scale
  ⟨e,claims,loss,draw,draw*scale - if exactBound then loss else 0⟩

def receiptBytes (b : Bundle) (msg : Bytes) (slot : Ptr) (cell : Cell) (rb : UInt8) : Bytes :=
  let x := portfolio b
  let k := quote b msg cell
  encode 8 0xce0df12a564da44a ++ [7,rb] ++ b.key ++ (msg.drop 8).take 60 ++ address b.ip ++
  encode 16 (width b * 1000000) ++ enc 16 x.price ++ enc 16 x.index ++ field b.risk.raw 177 4 ++
  field b.risk.raw 197 8 ++ field b.risk.raw 214 8 ++ encode 8 slot.toNat ++
  encode 4 cell.count ++ encode 8 cell.generation ++ enc 16 cell.q ++ enc 16 cell.weight ++
  enc 16 cell.cash ++ enc 8 cell.whole ++ field b.pool.raw 48 16 ++ encode 8 k.draw ++
  encode 16 k.claims ++ encode 16 k.refund ++ enc 16 k.equity ++ encode 16 k.loss

def progressBytes (b : Bundle) (k : Quote) (cell : Cell) (gb : UInt8) : Bytes :=
  encode 8 0x261d9ad26fda9fd7 ++ [7,gb] ++ address b.r ++ encode 4 cell.count ++
  enc 16 k.equity ++ Creation.zeros 33 ++ encode 8 1

end Program.CohortClosePlan
