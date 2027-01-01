import PlacementCrossRows

namespace Program.PlacementCrossQuote
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementCrossPrepare (Input)
open PlacementCrossResult (Allowed Output)
open PlacementCrossPrefix (rows flag)
open PlacementCrossSelected (raw)
open PlacementCrossTerms (pre post partition siblings absent)
open PlacementMarketMove (slot)
open PlaceIndex (count)
open Portfolio (Row)
open PlacementMarketQuote (Ready expected)
variable {b : Book} {s v : SvmState} {target margin record listing ix a : Ptr}
    {i : Nat} {mid : UInt32} {risk : Raw} {msg : Bytes}

structure Source (s : SvmState) (b : Book) (mid : UInt32) (ix a : Ptr) (msg : Bytes) (risk : Raw) :
    Prop where
  instruction : BytesAt s ix msg
  size : 152 ≤ msg.length
  market : Wire.read msg 63 4 = mid.toNat
  snapshot : BytesAt s a risk.data
  width : risk.data.length = 243
  rates : ActivateBounds.Valid risk
  ixLow : b.ctx.toNat+256 ≤ ix.toNat
  ixApart : ix.toNat+msg.length ≤ b.p.toNat ∨ b.p.toNat+1698 ≤ ix.toNat
  riskLow : b.ctx.toNat+256 ≤ a.toNat
  riskApart : a.toNat+243 ≤ b.p.toNat ∨ b.p.toNat+1698 ≤ a.toNat

def before (b : Book) (target : Ptr) (mid : UInt32) :=
  pre mid (rows b target (count b.m))

def after (b : Book) (target : Ptr) (mid : UInt32) :=
  post mid (rows b target (count b.m))

theorem address (h : Input b s margin record listing target mid) (out : Output b s v target mid i) :
    inputAddr (PlacementInsert.ptr b.p (v.readU64 (b.ctx+80))) 96 v = .ok (slot b.p i) v := by
  rw [out.selected];exact h.room.address i out.small v

theorem ready (h : Input b s margin record listing target mid)
    (ok : Allowed b target) (out : Output b s v target mid i)
    (src : Source s b mid ix a msg risk) (space : 192 ≤ v.stackSp.toNat) :
    Ready v b.ctx (slot b.p i) a ix (raw b target mid) msg risk
      (before b target mid) (after b target mid) (flag b target (count b.m)) := by
  have eq : before b target mid ++ after b target mid = rows b target (count b.m) :=
    partition (siblings h ok (Nat.le_refl _)).order (absent h ok)
  obtain ⟨im,len⟩ := PlacementCrossSelected.selected h out ok.2
  have ixLow := src.ixLow
  have aLow := src.riskLow
  have high := h.init.high
  have pos := PlacementCrossFrame.pos high
  have lo := h.init.site.view.lo
  have level := out.level
  have low := h.room.low
  have atI := h.room.pos i (Nat.le_of_lt out.small)
  have ins : BytesAt v ix msg := FundEvent.move src.instruction (fun j ge lt =>
    out.keep j (by omega) (by have := src.ixApart;omega))
  have snap : BytesAt v a risk.data := FundEvent.move src.snapshot (fun j ge lt =>
    out.keep j (by omega) (by have := src.riskApart;have := src.width;omega))
  have market : Wire.read msg 63 4 = Wire.read (raw b target mid) 0 4 :=
    src.market.trans (PlacementCrossSelected.key h).symm
  exact ⟨⟨space,im,by omega,by omega,ins,src.size,by omega,snap,
    src.width,src.rates,by omega,market⟩,by omega,by omega,by omega,by rw [eq];exact out.totals,
    out.restricted,PlacementCrossRows.checked h ok out src.rates⟩

def quote (b : Book) (target : Ptr) (mid : UInt32) (msg : Bytes) (risk : Raw) (cash prior : Ptr) :=
  expected msg (raw b target mid) risk cash prior
    (before b target mid) (after b target mid) (flag b target (count b.m))

/-- The actual prepare return fixes the slot, sibling totals, restriction,
and complete sorted row list used by the approval or refusal calculation. -/
theorem price {gen : Ptr} (h : Input b s margin record listing target mid)
    (op : PlacementMarkets.prepare b.ctx b.p margin record listing s = .ok gen v)
    (src : Source s b mid ix a msg risk) (space : 192 ≤ v.stackSp.toNat) (cash prior : Ptr) :
    ∃ i t, Output b s v target mid i ∧
      inputAddr (PlacementInsert.ptr b.p (v.readU64 (b.ctx+80))) 96 v = .ok (slot b.p i) v ∧
      PlacementMarketRead.Footprint v t b.ctx ∧
      PlacementMarkets.price b.ctx (slot b.p i) ix a cash prior v =
        PlacementWireReceipt.finish t (quote b target mid msg risk cash prior) := by
  obtain ⟨ok,_,i,out⟩ := PlacementCrossResult.committed h op
  obtain ⟨t,fr,done⟩ := PlacementMarketQuote.run (ready h ok out src space) cash prior
  exact ⟨i,t,out,address h out,fr,done⟩

end Program.PlacementCrossQuote
