import CrossDeficitRaised

namespace Program.CrossDeficitReport
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CollectSequence (bind)
open CrossDeficitPlan (Track signal step sequence)
open CrossDeficitEventSource (identity)
open FundBuffer (Source)
open CrossDeficitTotals (Totals)
open AdlPermitNet (Frame)
open OwnerTriple (logged)
variable {s t u : SvmState} {ctx ma q p : Ptr} {a : Track}

def issue (ctx ma q : Ptr) : SolanaM Unit := do
  CrossDeficit.totals ctx
  CrossDeficit.signal q ma (ctx+112) (ctx+128)

structure Inputs (s : SvmState) (ctx ma q : Ptr) (b : Bundle) (xs : List Item) (a : Track) : Prop where
  sums : Totals s ctx b xs a
  valid : ∀ x ∈ xs, PlacementPreview.sound x.leg = true
  id : Source s (q+42) (identity b)
  step : Source s (q+90) (encode 8 (step b))
  seq : Source s (ma+101) (encode 8 (sequence b))
  size : 103 ≤ b.s.raw.data.length
  margin : ctx.toNat+256 ≤ (ma+101).toNat
  account : ctx.toNat+256 ≤ (q+42).toNat
  session : ctx.toNat+256 ≤ (q+90).toNat
  room : 120 ≤ s.stackSp.toNat

theorem retained {ys : Bytes} (h : Source s p ys) (fr : Frame s t (ctx+112))
    (above : ctx.toNat+256 ≤ p.toNat) : Source t p ys := by
  have := p.toNat_lt
  have pos : (ctx+112).toNat = ctx.toNat+112 := u64_add_ofNat_toNat_noWrap (k:=112) (by omega)
  exact ⟨FundEvent.move h.image (fun j ge _ => fr.keep j (.inr (by omega))),
    by rw [fr.level];exact h.above⟩

theorem trans {xs ys : List Bytes} (h : traceOf t = traceOf (logged s ys)) (k : traceOf u = traceOf (logged t xs)) :
    traceOf u = traceOf (logged s (ys++xs)) := by
  simp only [traceOf,logged,Prod.mk.injEq] at h
  rw [k]
  simp only [traceOf,logged,h.1,h.2.1,h.2.2.1,h.2.2.2.1,h.2.2.2.2.1,
    h.2.2.2.2.2.1,h.2.2.2.2.2.2.1,h.2.2.2.2.2.2.2,List.map_append,List.append_assoc]

theorem issued (h : Inputs s ctx ma q b xs a) :
    ∃ t, issue ctx ma q s = .ok () t ∧ traceOf t = traceOf (logged s [signal b xs a]) ∧
      ∀ j : Ptr, ctx.toNat+256 ≤ j.toNat → t.mem j = s.mem j := by
  obtain ⟨u,op,fr,normal,cons⟩ := CrossDeficitTotals.result h.sums h.valid
  obtain ⟨t,send,posted⟩ := CrossDeficitEvents.advanced (a:=a) (xs:=xs)
    (retained h.id fr h.account) (retained h.step fr h.session) (retained h.seq fr h.margin)
    normal cons h.size (by rw [fr.level];exact h.room)
  have same : traceOf u = traceOf (logged s []) := by rw [OwnerTriple.noneLogged,fr.quiet]
  refine ⟨t,by rw [issue,bind op,send],trans same posted.trace,?_⟩
  intro j above
  have := j.toNat_lt
  have := h.sums.above
  have pos : (ctx+112).toNat = ctx.toNat+112 := u64_add_ofNat_toNat_noWrap (k:=112) (by omega)
  exact (posted.keep j (by rw [fr.level];omega)).trans (fr.keep j (.inr (by omega)))

end Program.CrossDeficitReport
