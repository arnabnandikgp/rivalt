import CohortCloseInsurance
import CohortCloseReceipt

namespace Program.CohortCloseConserved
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
open CohortCloseBooks (Changes Ledger changed)

open CohortCloseReceipt (Receipt saved reserved)
open CohortCloseInsurance (Transfer transferred)
open CohortCloseBoundReceipt (Matches positive negative totals bounded allBreached)
open ReceiptFinalHistorical (mark price maintenance exactDeficit)

theorem stored : (result rt slot msg b p gen).r = (start rt b msg slot p.cell p.rb p.gb).r ∧
    (result rt slot msg b p gen).g = (start rt b msg slot p.cell p.rb p.gb).g := by
  unfold result booked drawn
  split <;> exact ⟨rfl,rfl⟩

structure Conserved (b z : Bundle) (cell : Cell) (k : Quote) : Prop where
  moved : Ledger b z cell k
  charged : Transfer b z k
  backing : allocated z.cash ≤ custody z.cash
  assets : source z.cash + custody z.cash = source b.cash + custody b.cash
  claims : available z.cash + k.claims + k.refund =
    available b.cash + cell.cash.toNat + k.draw*scale
  total : available z.cash + k.claims + k.refund ≤ cap*scale
  live : active z.r z.g
  receipt : Receipt b cell k z.r
  exposure : (takeover (portfolio b) cell.q).q = (portfolio b).leg.q + cell.q
  neutral : claim (takeover (portfolio b) cell.q) (portfolio b).price (portfolio b).index =
    claim (portfolio b).leg (portfolio b).price (portfolio b).index
  funded : (initial (portfolio b) cell.q + atoms b.c 94 + atoms b.ip 137 : Nat) * scale ≤ collateral b
  capacity : (takeover (portfolio b) cell.q).q.natAbs + atoms b.c 86 ≤ atoms b.c 78
  journal : cell.cash - (cell.cash + k.draw*(scale : Int)) + k.draw*(scale : Int) = 0

theorem conserved (ok : Commit rt slot msg b tail p post gen) :
    Conserved b (result rt slot msg b p gen) p.cell (quote b msg p.cell) := by
  have w := widths ok.ready.initial.2.2.1
  have wr := changed rt slot msg b p gen
  obtain ⟨live,rcv,_,_,good⟩ := guaranteed ok.ready
  have move := CohortCloseBooks.moved w good ok.space wr
  have pay := transferred w good ok.space wr
  obtain ⟨parts,cap⟩ := reserved ok.ready
  obtain ⟨free,size⟩ := CohortCloseSafety.floor rcv
  have value := CohortCloseBooks.liquidity w ok.space wr cap
  obtain ⟨q,v⟩ := CohortCloseSafety.transfer (portfolio b) p.cell.q
  refine ⟨move,pay,?_,?_,?_,?_,?_,?_,q,v,free,size,by omega⟩
  · rw [move.allocation,pay.dst]
    exact Nat.add_le_add_right good.2.1 _
  · rw [pay.dst,← Nat.add_assoc,Nat.add_right_comm,pay.src]
  · rw [value.1];exact parts
  · rw [value.1,parts];exact cap
  · rw [stored.1,stored.2];exact live
  · rw [stored.1];exact saved ok.ready

theorem claims (ok : Conserved b z cell k) (xs : List (Int × Int)) (known : Matches z.r xs) :
    (∀ m ∈ xs, CohortCloseBoundTerms.Breached (mark z.r) (price z.r * maintenance z.r) m) ∧
    positive z.r xs ≤ k.claims ∧ negative z.r xs ≤ k.loss ∧
    (exactDeficit z.r → negative z.r xs = k.loss ∧ positive z.r xs = k.claims) := by
  rw [← ok.receipt.profits,← ok.receipt.insured]
  exact ⟨allBreached ok.live.1 known,bounded ok.live.1 known⟩

theorem committed (h : attempt rt slot msg rows = some (out,ev)) :
    ∃ b tail p post gen, rows = Bundle.list b tail ∧ Commit rt slot msg b tail p post gen ∧
      out = (result rt slot msg b p gen).list post ∧ ev = events b msg p gen ∧
      Conserved b (result rt slot msg b p gen) p.cell (quote b msg p.cell) := by
  obtain ⟨b,tail,p,post,gen,rfl,ok,rfl,rfl⟩ := projected h
  exact ⟨b,tail,p,post,gen,rfl,ok,rfl,rfl,conserved ok⟩

end Program.CohortCloseConserved
