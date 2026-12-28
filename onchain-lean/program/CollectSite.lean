import CollectRiskFind

namespace Program.CollectSite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio

/-! Common context before each slot. Only the in-use bitmap may
change in the header while locating the two records. -/
structure Site (s : SvmState) (ctx p : Ptr) (e : Env) (c : Context) (m : Raw)
    (xs : List Raw) (used : List Key) : Prop where
  view : View s ctx xs used
  id : Address.Stored (input s) (s.readU64 ctx) e.runtime.clearing
  domain : Address.Stored (input s) (AccountView.keyPtr (s.readU64 (ctx+8))) c.domain.key
  time : ObserveTime.Values s (ctx+40) e.clock
  margin : BytesAt s p m.data
  size : m.data.length = 1698
  above : 0x400000000 ≤ p.toNat

variable {s t y : SvmState} {ctx p r : Ptr} {f : Found} {keys : RiskWire.Keys}
    {e : Env} {c : Context} {m st risk : Raw} {xs : List Raw} {used : List Key}
    {dir : RiskWire.Directory} {i n : Nat} {z : Sums}

theorem selected (src : Site s ctx p e c m xs used) (cap : i < 16)
    (dirKey : dir c.domainId (RiskWire.marketAt m i) = some keys)
    (one : RiskWire.lookup xs keys.state = some st) (sl : st.data.length = 51)
    (two : RiskWire.lookup xs keys.risk = some risk) (rl : risk.data.length = 243)
    (ok : Valid e st keys.market)
    (found : Located s t ctx (slot p i) f keys xs used st risk) :
    CollectDirectory.Selected t p ctx f e c m st risk dir xs i keys := by
  have v := src.view
  have hi := v.hi
  have lo := v.lo
  have level := found.effect.level
  have stable := found.effect.above lo hi
  have above := src.above
  have pos : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  have snap := CollectTable.image found.risk (by omega)
  have im : BytesAt t p m.data := FundEvent.move src.margin (fun j a _ => stable _ (by omega))
  refine ⟨dirKey,one,two,ok.1,ok.2,?_,?_,found.market,found.state,sl,snap,rl,?_,
    CollectDirectory.index im src.size cap⟩
  · rw [found.pid];exact high v found.effect src.id
  · rw [found.domain];exact high v found.effect src.domain
  · exact src.time.preserved (by omega)
      (fun j a _ => found.effect.keep j (by omega) (.inr (by omega)))

structure RowSpace (s : SvmState) (ctx r : Ptr) (z : Sums) : Prop where
  room : 304 ≤ s.stackSp.toNat
  lo : ctx.toNat+160 ≤ r.toNat
  hi : r.toNat+64 ≤ 0x400000000
  old : StoredSums s ctx z

theorem retained (v : View s ctx xs used) (fr : Effect s t ctx n) (old : StoredSums s ctx z) :
    StoredSums t ctx z := by
  have hi := v.hi
  have lo := v.lo
  have same (j : Ptr) (small : 80 ≤ j.toNat) (endPos : j.toNat ≤ 112) :
      WideMemory.value t (ctx+j) = WideMemory.value s (ctx+j) := by
    have pos : (ctx+j).toNat = ctx.toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun l ge _ => fr.keep l (by omega) (.inr (by omega)))
  exact ⟨(same 80 (by decide) (by decide)).trans old.owed,
    (same 96 (by decide) (by decide)).trans old.risk,
    (same 112 (by decide) (by decide)).trans old.losses⟩

theorem startRow (src : Site s ctx p e c m xs used) (room : RowSpace s ctx r z)
    (found : Located s t ctx (slot p i) f keys xs used st risk) (rl : risk.data.length = 243) :
    CollectRowTotals.Start t p (AccountView.dataPtr f.risk) ctx r m risk z := by
  have v := src.view
  have hi := v.hi
  have lo := v.lo
  have level := found.effect.level
  have stable := found.effect.above lo hi
  have above := src.above
  have snap : 0x400000000 ≤ (AccountView.dataPtr f.risk).toNat := found.risk.above
  have im : BytesAt t p m.data := FundEvent.move src.margin (fun j a _ => stable _ (by omega))
  have start := room.lo
  have stop := room.hi
  have space := room.room
  exact ⟨⟨im,src.size,⟨found.risk.bytes.fits,found.risk.bytes.data⟩,rl,
    by omega,by omega,by omega,by omega⟩,by omega,by omega,by omega,retained v found.effect room.old⟩

end Program.CollectSite
