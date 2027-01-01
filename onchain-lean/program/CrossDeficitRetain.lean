import CrossDeficitGate

namespace Program.CrossDeficitRetain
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

open CrossDeficitPlan (Track changed changeable fresh next gate)
open CrossDeficitFilter (commit restrict)
open CrossDeficitStage (State Changed)
open CrossDeficitHold (hold)
open CrossDeficitVisible (write)
open CollectSequence (bind refused)
open CrossDeficitPolicy (change)
open FundChunk (Chunk)
variable {s t u v : SvmState} {ctx session p r len : Ptr} {a : Track} {ls : List Nat}

open FundBuffer (Source)
open CrossDeficitEventSource (identity identityLength)
open WideDivide (pack)
open WideMemory (value)
open CrossDeficitPrepare (net)

structure Before (s : SvmState) (ctx session p : Ptr) (b : Bundle) (x : Item) : Prop where
  id : Source s (dataPtr session+42) (identity b)
  market : Source s p (encode 4 (mid x))
  amount : value s (ctx+112) = pack (net x)
  sp : s.stackSp.toNat ≤ ctx.toNat
  room : 112 ≤ s.stackSp.toNat
  low : ctx.toNat+256 ≤ p.toNat
  high : p.toNat+4 ≤ session.toNat
  wide : 103 ≤ b.s.raw.data.length

theorem retained (h : CrossDeficitGate.Inputs s ctx session p r len a ls x xs)
    (im : Before s ctx session p b x)
    (ch : Chunk s u (dataPtr r) 243 (changed x.risk.raw))
    {ys : List Nat} (fit : 103+4*ys.length ≤ len.toNat) (delta : Changed u v ctx session ys) :
    CrossDeficitNotify.Images v ctx session p r b x := by
  have := h.apart
  have := h.state.data
  have := h.state.above
  have := h.state.fit
  have := im.sp
  have := im.low
  have := im.high
  have id : (dataPtr session+42).toNat = (dataPtr session).toNat+42 :=
    u64_add_ofNat_toNat_noWrap (k:=42) (by omega)
  have amt : (ctx+112).toNat = ctx.toNat+112 := u64_add_ofNat_toNat_noWrap (k:=112) (by omega)
  have lev : v.stackSp = s.stackSp := delta.level.trans ch.level
  have valueEq : value v (ctx+112) = value s (ctx+112) :=
    WideMemory.unchanged (by unfold WideMemory.Fits;omega) (fun j ge lt =>
      (delta.keep j (.inl (by omega)) (.inl (by omega))).trans
        (ch.frame j (by unfold inSpanNat;omega)))
  refine ⟨⟨?_,by rw [lev];omega⟩,⟨?_,by rw [lev];omega⟩,⟨?_,by rw [lev];omega⟩,
    valueEq.trans im.amount,by rw [lev];omega,by rw [lev];exact im.room,
    by omega,im.low,by omega,h.size,im.wide⟩
  · refine FundEvent.move im.id.image (fun j ge lt => ?_)
    rw [identityLength im.wide] at lt
    exact (delta.keep j (.inr (by omega)) (.inl (by omega))).trans
      (ch.frame j (by unfold inSpanNat;omega))
  · refine FundEvent.move im.market.image (fun j ge lt => ?_)
    rw [width] at lt
    exact (delta.keep j (.inr (by omega)) (.inl (by omega))).trans
      (ch.frame j (by unfold inSpanNat;omega))
  · exact FundEvent.move ch.write.data (fun j ge _ =>
      delta.keep j (.inr (by omega)) (.inr (by omega)))

end Program.CrossDeficitRetain
