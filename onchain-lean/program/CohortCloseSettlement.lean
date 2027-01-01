import CohortCloseLane

namespace Program.CohortCloseSettlement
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

open CohortCloseLane (flip)
open FlatDefaultRule (epoch period old limit funded source custody allocated settled available prior token)

def gross (b : Bundle) (k : Quote) :=
  (if period b.cash = epoch b.cash then old b.cash else 0) + k.draw

abbrev budget (b : Bundle) (k : Quote) :=
  let f := b.cash
  k.draw ≤ funded f ∧ funded f ≤ cap ∧ funded f ≤ source f ∧
  limit f ≤ cap ∧ old f ≤ limit f ∧ period f ≤ epoch f ∧ gross b k ≤ limit f ∧
  prior f < scale ∧ available f + prior f ≤ custody f * scale ∧
  available f + prior f + k.draw * scale ≤ cap * scale ∧ custody f + k.draw < 2^64

abbrev backing (b : Bundle) (cell : Cell) (k : Quote) :=
  allocated b.cash ≤ cap ∧ allocated b.cash ≤ custody b.cash ∧
  Venue.Tick.backed cell = true ∧ cell.whole.toNat ≤ atoms b.l 44 ∧
  (k.draw = 0 ∨ budget b k)

abbrev drawOK (b : Bundle) (k : Quote) :=
  k.draw = 0 ∨ token b.cash ∧ advances b.i 84 ∧ advances b.j 196 ∧ amount b.j 148 + k.draw < 2^128

abbrev room (b : Bundle) (cell : Cell) (k : Quote) :=
  drawOK b k ∧ cell.generation+1 < 2^64 ∧ allocated b.cash + k.draw ≤ cap ∧
  advances b.l 68 ∧ advances b.pool 80

abbrev counters (b : Bundle) (cell : Cell) :=
  advances b.ma 101 ∧ advances b.ex 116 ∧
  (flip b cell = false ∨ advances b.ip 129)

def liquid (b : Bundle) (cell : Cell) (k : Quote) :=
  available b.cash + cell.cash.toNat + k.draw*scale - (k.claims+k.refund)

def journal (b : Bundle) (k : Quote) :=
  put (put (put (put b.j.raw.data 116 (encode 8 (epoch b.cash))) 124
    (encode 8 (gross b k))) 148 (encode 16 (amount b.j 148 + k.draw))) 196 (advance b.j 196)

def drawn (b : Bundle) (k : Quote) : Bundle :=
  if k.draw = 0 then b else
  {b with
    i := withData b.i (put (put b.i.raw.data 76 (encode 8 (funded b.cash-k.draw))) 84 (advance b.i 84))
    v := withData b.v (put b.v.raw.data 64 (encode 8 (source b.cash-k.draw)))
    w := withData b.w (put b.w.raw.data 64 (encode 8 (custody b.cash+k.draw)))
    j := withData b.j (journal b k)}

def ledger (b : Bundle) (cell : Cell) (k : Quote) :=
  put (put (put b.l.raw.data 44 (encode 8 (atoms b.l 44-cell.whole.toNat))) 60
    (encode 8 (settled b.cash+cell.whole.toNat+k.draw))) 68 (advance b.l 68)

def booked (b : Bundle) (cell : Cell) (k : Quote) :=
  {drawn b k with
    l := withData b.l (ledger b cell k)
    pool := withData b.pool (put (put b.pool.raw.data 48 (encode 16 (liquid b cell k))) 80
      (advance b.pool 80))}

def event (b : Bundle) (msg : Bytes) (cell : Cell) (k : Quote) :=
  let x := portfolio b
  encode 8 0x4ab0497a47c05fd6 ++ [7] ++ b.key ++ address b.r ++ (msg.drop 8).take 60 ++
  encode 8 (cell.generation+1) ++ address b.ip ++ enc 16 cell.q ++ encode 4 cell.count ++
  enc 16 cell.cash ++ enc 8 cell.whole ++ enc 16 x.price ++ enc 16 x.index ++
  enc 16 k.equity ++ encode 16 k.claims ++ encode 16 k.refund ++ encode 8 k.draw ++
  encode 16 (liquid b cell k) ++ enc 16 cell.cash ++ enc 16 (cell.cash + k.draw*(scale : Int)) ++
  encode 16 (k.draw*scale)

end Program.CohortCloseSettlement
