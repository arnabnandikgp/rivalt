import CohortCloseSafety
import FlatDefaultRead

namespace Program.CohortCloseBooks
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

open CohortCloseDecision
open CohortCloseSettlement
open CohortCloseLane
variable {tail post out : List Row} {ev : List Bytes} {p : Plan} {gen : Nat}
open CohortCloseConsent
open FlatDefaultRule (allocated settled funded source custody available prior epoch period limit old)
open ReceiptFinalHistorical (active committed)
variable {k : Quote} {cell : Cell} {z : Bundle}
open CohortCloseSafety (Width Range guaranteed widths bounds)
open FlatDefaultRead (block)

structure Changes (b z : Bundle) (cell : Cell) (k : Quote) : Prop where
  ledger : z.l = withData b.l (CohortCloseSettlement.ledger b cell k)
  pool : z.pool = withData b.pool (put (put b.pool.raw.data 48 (encode 16 (liquid b cell k))) 80
      (advance b.pool 80))
  reserve : z.i = (drawn b k).i
  src : z.v = (drawn b k).v
  dst : z.w = (drawn b k).w
  journal : z.j = (drawn b k).j

theorem changed (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) (p : Plan) (gen : Nat) :
    Changes b (result rt slot msg b p gen) p.cell (quote b msg p.cell) := by
  let k := quote b msg p.cell
  change Changes b (receiverRows (booked (start rt b msg slot p.cell p.rb p.gb) p.cell k)
    p.cell gen) p.cell k
  by_cases h : k.draw = 0
  · constructor <;> simp only [booked,drawn,ite_eq_left h] <;> rfl
  · constructor <;> simp only [booked,drawn,ite_eq_right h] <;> rfl

structure Ledger (b z : Bundle) (cell : Cell) (k : Quote) : Prop where
  debit : atoms z.l 44 + cell.whole.toNat = atoms b.l 44
  fees : atoms z.l 52 = atoms b.l 52
  credit : settled z.cash = settled b.cash + cell.whole.toNat + k.draw
  sequence : atoms z.l 68 = atoms b.l 68 + 1
  allocation : allocated z.cash = allocated b.cash + k.draw
  capped : allocated z.cash ≤ cap

theorem allocation (a : Bundle) :
    allocated a.cash = atoms a.l 44 + atoms a.l 52 + settled a.cash := rfl

theorem moved (w : Width b) (ok : backing b cell k) (yes : room b cell k)
    (written : Changes b z cell k) : Ledger b z cell k := by
  have sz := w.l
  have enough := ok.2.2.2.1
  have fit := yes.2.2.1
  rw [allocation] at fit
  unfold cap at fit
  have a := block b.l.raw.data 44 8 (atoms b.l 44 - cell.whole.toNat) (by omega) (by omega)
  have c := a.next 60 8 (settled b.cash + cell.whole.toNat + k.draw) (by omega) (by omega)
  have d := c.next 68 8 _ (by rw [a.length];omega) yes.2.2.2.1
  have act : atoms z.l 44 = atoms b.l 44 - cell.whole.toNat := by
    rw [written.ledger]
    exact (d.before 44 8).trans ((c.before 44 8).trans a.here)
  have fee : atoms z.l 52 = atoms b.l 52 := by
    rw [written.ledger]
    exact (d.before 52 8).trans ((c.before 52 8).trans (a.after 52 8))
  have dep : settled z.cash = settled b.cash + cell.whole.toNat + k.draw := by
    change atoms z.l 60 = _
    rw [written.ledger]
    exact (d.before 60 8).trans c.here
  have bill : allocated z.cash = allocated b.cash + k.draw := by rw [allocation,allocation b];omega
  exact ⟨by omega,fee,dep,by rw [written.ledger];exact d.here,bill,by rw [bill];exact yes.2.2.1⟩

theorem liquidity (w : Width b) (yes : room b cell k) (written : Changes b z cell k)
    (bound : available b.cash + cell.cash.toNat + k.draw*scale ≤ cap*scale) :
    available z.cash = liquid b cell k ∧ atoms z.pool 80 = atoms b.pool 80 + 1 := by
  have sz := w.pool
  have fit : liquid b cell k < 256^16 := by
    unfold liquid
    unfold scale cap at *
    omega
  have a := block b.pool.raw.data 48 16 _ (by omega) fit
  have c := a.next 80 8 _ (by omega) yes.2.2.2.2
  change amount z.pool 48 = _ ∧ _
  rw [written.pool]
  exact ⟨(c.before 48 16).trans a.here,c.here⟩

end Program.CohortCloseBooks
