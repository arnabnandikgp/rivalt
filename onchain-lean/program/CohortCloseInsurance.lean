import CohortCloseBooks

namespace Program.CohortCloseInsurance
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

structure Journal (b z : Bundle) (k : Quote) : Prop where
  day : period z.cash = epoch b.cash
  sameLimit : limit z.cash = limit b.cash
  charged : old z.cash = gross b k
  capped : old z.cash ≤ limit z.cash
  prior : prior z.cash = prior b.cash
  paid : amount z.j 148 = amount b.j 148 + k.draw
  refund : amount z.j 164 = amount b.j 164
  applied : amount z.j 180 = amount b.j 180
  sequence : atoms z.j 196 = atoms b.j 196 + 1

theorem paid (w : Width b) (yes : budget b k) (ok : drawOK b k)
    (written : Changes b z cell k) (pos : k.draw ≠ 0) : Journal b z k := by
  have sz := w.j
  obtain ⟨_,_,_,fit,_,_,charge,_⟩ := yes
  obtain ⟨_,_,seq,paid⟩ := ok.resolve_left pos
  have bound : gross b k < 256^8 := by unfold cap at fit;omega
  have data : z.j.raw.data = journal b k := by
    rw [written.journal,drawn,ite_eq_right pos];rfl
  have e := block b.j.raw.data 116 8 (epoch b.cash) (by omega) (OwnerDelegate.readBound _ _ _)
  have a := e.next 124 8 (gross b k) (by omega) bound
  have c := a.next 148 16 _ (by rw [e.length];omega) paid
  have d := c.next 196 8 _ (by rw [a.length,e.length];omega) seq
  have k1 : limit z.cash = limit b.cash := by
    change atoms z.j 108 = _
    unfold atoms
    rw [data]
    exact (d.before 108 8).trans ((c.before 108 8).trans ((a.before 108 8).trans (e.before 108 8)))
  have k2 : old z.cash = gross b k := by
    change atoms z.j 124 = _
    unfold atoms
    rw [data]
    exact (d.before 124 8).trans ((c.before 124 8).trans a.here)
  refine ⟨?_,k1,k2,by rw [k1,k2];exact charge,?_,?_,?_,?_,?_⟩
  · change atoms z.j 116 = _
    unfold atoms
    rw [data]
    exact (d.before 116 8).trans ((c.before 116 8).trans ((a.before 116 8).trans e.here))
  · change amount z.j 132 = _
    unfold amount
    rw [data]
    exact (d.before 132 16).trans ((c.before 132 16).trans ((a.after 132 16).trans (e.after 132 16)))
  · unfold amount
    rw [data]
    exact (d.before 148 16).trans c.here
  · unfold amount
    rw [data]
    exact (d.before 164 16).trans ((c.after 164 16).trans ((a.after 164 16).trans (e.after 164 16)))
  · unfold amount
    rw [data]
    exact (d.before 180 16).trans ((c.after 180 16).trans ((a.after 180 16).trans (e.after 180 16)))
  · unfold atoms
    rw [data]
    exact d.here

structure Transfer (b z : Bundle) (k : Quote) : Prop where
  insurance : funded z.cash + k.draw = funded b.cash
  src : source z.cash + k.draw = source b.cash
  dst : custody z.cash = custody b.cash + k.draw
  noDraw : k.draw = 0 → z.i = b.i ∧ z.v = b.v ∧ z.w = b.w ∧ z.j = b.j
  applied : k.draw ≠ 0 → Journal b z k ∧ atoms z.i 84 = atoms b.i 84 + 1 ∧
    funded z.cash ≤ source z.cash

theorem transferred (w : Width b) (ok : backing b cell k) (yes : room b cell k)
    (written : Changes b z cell k) : Transfer b z k := by
  by_cases n : k.draw = 0
  · have eq : z.i = b.i ∧ z.v = b.v ∧ z.w = b.w ∧ z.j = b.j := by
      rw [written.reserve,written.src,written.dst,written.journal,drawn,ite_eq_left n]
      exact ⟨rfl,rfl,rfl,rfl⟩
    refine ⟨?_,?_,?_,fun _ => eq,fun no => False.elim (no n)⟩
    · change atoms z.i 76 + k.draw = _
      rw [eq.1,n,Nat.add_zero];rfl
    · change atoms z.v 64 + k.draw = _
      rw [eq.2.1,n,Nat.add_zero];rfl
    · change atoms z.w 64 = _
      rw [eq.2.2.1,n,Nat.add_zero];rfl
  have charge := ok.2.2.2.2.resolve_left n
  have j := paid w charge yes.1 written n
  obtain ⟨suff,fit,back,_,_,_,_,_,_,_,full⟩ := charge
  have seq := (yes.1.resolve_left n).2.1
  have si := w.i
  have max : source b.cash < 256^8 := OwnerDelegate.readBound ..
  have i := block b.i.raw.data 76 8 (funded b.cash-k.draw) (by omega) (by unfold cap at fit;omega)
  have a := i.next 84 8 _ (by omega) seq
  have v := block b.v.raw.data 64 8 (source b.cash-k.draw) (by rw [w.v];decide) (by omega)
  have x := block b.w.raw.data 64 8 _ (by rw [w.w];decide) full
  have eq : funded z.cash = funded b.cash-k.draw ∧ atoms z.i 84 = atoms b.i 84 + 1 := by
    change atoms z.i 76 = _ ∧ _
    rw [written.reserve,drawn,ite_eq_right n]
    exact ⟨(a.before 76 8).trans i.here,a.here⟩
  have src : source z.cash = source b.cash-k.draw := by
    change atoms z.v 64 = _
    rw [written.src,drawn,ite_eq_right n]
    exact v.here
  have dst : custody z.cash = custody b.cash+k.draw := by
    change atoms z.w 64 = _
    rw [written.dst,drawn,ite_eq_right n]
    exact x.here
  exact ⟨by omega,by omega,dst,fun h => False.elim (n h),fun _ => ⟨j,eq.2,by omega⟩⟩

end Program.CohortCloseInsurance
