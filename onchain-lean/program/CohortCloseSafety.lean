import CohortCloseConsent
import CohortCloseBoundMember

namespace Program.CohortCloseSafety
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

/-- Minimum widths for the exact fields used by book and receipt projections. -/
structure Width (b : Bundle) : Prop where
  m : 83 ≤ b.m.raw.data.length
  i : 92 ≤ b.i.raw.data.length
  v : b.v.raw.data.length = 165
  l : 76 ≤ b.l.raw.data.length
  w : b.w.raw.data.length = 165
  pool : 88 ≤ b.pool.raw.data.length
  j : 204 ≤ b.j.raw.data.length
  risk : 243 ≤ b.risk.raw.data.length
  ma : 162 ≤ b.ma.raw.data.length
  ip : 157 ≤ b.ip.raw.data.length
  ex : 124 ≤ b.ex.raw.data.length

theorem widths (h : header rt b) : Width b := by
  obtain ⟨_,⟨_,m,i,_⟩,⟨_,_,_,_,v,w⟩,⟨l,_,pool,_,j,_⟩,⟨_,risk,_⟩,⟨ma,_,ip,_,ex,_⟩⟩ := h
  exact ⟨m.2.2.1,i.2.2.1,v.2.2.1,l.2.2.1,w.2.2.1,pool.2.2.1,j.2.2.1,
    risk.2.2.1,ma.2.2.1,ip.2.2.1,ex.2.2.1⟩

structure Range (b : Bundle) (cell : Cell) (k : Quote) : Prop where
  cash : 0 ≤ cell.cash
  limit : cell.cash < 2^127
  claims : k.claims ≤ cap*scale
  loss : k.loss ≤ cap*scale
  draw : k.draw ≤ funded b.cash
  capIn : funded b.cash ≤ cap
  refund : k.refund ≤ k.draw*scale

theorem bounds (h : Ready rt slot msg b tail p) : Range b p.cell (quote b msg p.cell) := by
  obtain ⟨_,_,_,nonneg,max,claims,loss,_,pay,insurance,_⟩ := h.valid
  exact ⟨nonneg,max,claims,loss,pay,insurance,Nat.sub_le _ _⟩

theorem guaranteed (h : Ready rt slot msg b tail p) :
    active (start rt b msg slot p.cell p.rb p.gb).r (start rt b msg slot p.cell p.rb p.gb).g ∧
    receiverOK b p.cell.q ∧ marker b ∧ advances b.ex 108 ∧ backing b p.cell (quote b msg p.cell) := by
  obtain ⟨_,_,_,_,_,_,_,valid,_,_,ok⟩ := h.valid
  exact ⟨valid,ok⟩

theorem transfer (x : Portfolio.Row) (q : Int) :
    (takeover x q).q = x.leg.q + q ∧ claim (takeover x q) x.price x.index =
      claim x.leg x.price x.index := by
  refine ⟨rfl,?_⟩
  simpa [takeover] using PlacementPreview.value (x:=x) (qty:=q) (price:=x.price)

theorem floor (ok : receiverOK b cell.q) :
    (initial (portfolio b) cell.q + atoms b.c 94 + atoms b.ip 137 : Nat) * scale ≤ collateral b ∧
    (takeover (portfolio b) cell.q).q.natAbs + atoms b.c 86 ≤ atoms b.c 78 := by
  obtain ⟨_,_,_,_,room,_,_,_,reserve⟩ := ok
  rw [(transfer _ _).1]
  simp only [free] at reserve
  unfold scale at *
  exact ⟨by omega,room⟩

end Program.CohortCloseSafety
