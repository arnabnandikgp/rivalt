import CrossDeficitReport

namespace Program.CrossDeficitPublish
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
open CrossDeficitPlan (Track step sequence signal)
open CrossDeficitEventSource (identity identityLength)
open CrossDeficitCounters (Raised room)
open CrossDeficitReport (issue)
open OwnerTriple (logged)
open WideMemory (value)
variable {s t u : SvmState} {ctx ma q : Ptr} {a : Track}

structure Inputs (s : SvmState) (ctx ma q : Ptr) (b : Bundle) (xs : List Item) (a : Track) : Prop where
  sums : CrossDeficitTotals.Totals s ctx b xs a
  valid : ∀ x ∈ xs, PlacementPreview.sound x.leg = true
  id : FundBuffer.Source s (q+42) (identity b)
  size : 103 ≤ b.s.raw.data.length
  above : ctx.toNat+256 ≤ ma.toNat
  apart : ma.toNat+162 ≤ q.toNat
  top : q.toNat+103 < 2^64
  room : 120 ≤ s.stackSp.toNat
  image : ∃ bytes, CrossDeficitRaised.Fields s ma q b bytes

theorem moved (h : Inputs s ctx ma q b xs a) (out : Raised s t ma q b) :
    CrossDeficitReport.Inputs t ctx ma q b xs a := by
  have := h.above
  have := h.apart
  have := h.top
  have := h.sums.above
  have mm : (ma+101).toNat = ma.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have ss : (q+90).toNat = q.toNat+90 := u64_add_ofNat_toNat_noWrap (k:=90) (by omega)
  have ii : (q+42).toNat = q.toNat+42 := u64_add_ofNat_toNat_noWrap (k:=42) (by omega)
  have same (j : Nat) (lt : j ≤ 208) :
      value t (ctx+UInt64.ofNat j) = value s (ctx+UInt64.ofNat j) := by
    have addr : (ctx+UInt64.ofNat j).toNat = ctx.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun i _ hi => out.frame i (by unfold inSpanNat;omega) (by unfold inSpanNat;omega))
  have id := FundEvent.move (t:=t) h.id.image (fun j ge lt =>
    out.frame j (by unfold inSpanNat;omega) (by rw [identityLength h.size] at lt;unfold inSpanNat;omega))
  exact ⟨⟨h.sums.space,by rw [out.level];omega,(same 208 (by decide)).trans h.sums.equity,
    (same 160 (by decide)).trans h.sums.weight,(same 96 (by decide)).trans h.sums.adjustment⟩,
    h.valid,⟨id,by rw [out.level];omega⟩,⟨out.session,by rw [out.level];omega⟩,
    ⟨out.margin,by rw [out.level];omega⟩,h.size,by omega,by omega,by omega,
    by rw [out.level];exact h.room⟩

structure Published (s t : SvmState) (ctx ma q : Ptr) (b : Bundle) (xs : List Item) (a : Track) : Prop where
  session : BytesAt t (q+90) (encode 8 (step b))
  margin : BytesAt t (ma+101) (encode 8 (sequence b))
  keep : ∀ j : Ptr, ctx.toNat+256 ≤ j.toNat → ¬inSpanNat (ma+101) 8 j →
    ¬inSpanNat (q+90) 8 j → t.mem j = s.mem j
  event : traceOf t = traceOf (logged s [signal b xs a])

def publish (ctx ma q : Ptr) : SolanaM Unit := do
  CrossDeficit.advance q ma
  issue ctx ma q

theorem committed (h : Inputs s ctx ma q b xs a) (ok : room b) :
    ∃ t, publish ctx ma q s = .ok () t ∧ Published s t ctx ma q b xs a := by
  obtain ⟨bytes,fields⟩ := h.image
  obtain ⟨both,out⟩ := CrossDeficitRaised.checked fields
  obtain ⟨u,op⟩ := both.mpr ok
  have current := moved h (out _ op)
  obtain ⟨t,report,sent,frame⟩ := CrossDeficitReport.issued current
  have quiet : traceOf u = traceOf (logged s []) := by rw [OwnerTriple.noneLogged,(out _ op).trace]
  refine ⟨t,by rw [publish,bind op,report],?_,?_,?_,CrossDeficitReport.trans quiet sent⟩
  · exact FundEvent.move (out _ op).session (fun j ge _ => frame j (Nat.le_trans current.session ge))
  · exact FundEvent.move (out _ op).margin (fun j ge _ => frame j (Nat.le_trans current.margin ge))
  · exact fun j ge m r => (frame j ge).trans ((out _ op).frame j m r)

end Program.CrossDeficitPublish
