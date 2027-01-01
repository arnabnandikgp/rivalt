import PlacementPricing
import PlacementMarkets

namespace Program.PlacementMarketDraft
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Layout)
open PlacementExposure (Reads)
open PlacementDraftCheck (Effort)
open PlacementCostModel (signed)
open PlacementAppend (Balance)
open Portfolio (Row quantum)
open PlacementPreview (dimensions previewOK)
open CollectSequence (bind refused)
variable {s t : SvmState} {p d slot a cash frac prior q l : Ptr} {x : Row}
    {xs pre post : List Row} {qty limit gen : Int} {buy reduce : Bool}

/-- Prior siblings have already been priced. The draft may change its own
scratch, but both aggregate values must survive the selected-leg preview. -/
theorem preserved (h : Space p) (sep : d.toNat+96 ≤ p.toNat)
    (fr : Effort s t d) (before : Balance s p xs) : Balance t p xs := by
  have off : (p+48).toNat = p.toNat+48 := by
    unfold Space at h
    exact u64_add_ofNat_toNat_noWrap (k:=48) (by omega)
  have hold : WideMemory.value t p = WideMemory.value s p :=
    WideMemory.unchanged (h.fit 0) (fun j lo _ => fr.keep j (by omega))
  have debit : WideMemory.value t (p+48) = WideMemory.value s (p+48) :=
    WideMemory.unchanged (by unfold Space at h;unfold WideMemory.Fits;omega)
      (fun j lo _ => fr.keep j (by omega))
  exact ⟨hold.trans before.weighted,debit.trans before.debit⟩

def draft (d p slot a cash frac prior fee q l : Ptr) (buy restricted reduce : Bool) :
    SolanaM Ptr := do
  PlacementDraft.check d slot a q l buy
  PlacementPortfolio.quote p slot a cash frac prior fee q l buy restricted reduce

theorem run (h : Space p) (sep : d.toNat+96 ≤ p.toNat)
    (balance : Balance s p (pre ++ post))
    (data : Reads s p slot a x) (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ d.toNat)
    (scope : dimensions (pre ++ x::post) cash.toNat frac.toNat prior.toNat qty limit = true)
    (dir : reduce = true → x.leg.q*qty < 0 ∧ qty.natAbs ≤ x.leg.q.natAbs) (live : 0 < gen)
    (lots : signed q.toNat buy = qty) (atLimit : (l.toNat : Int)*quantum = limit)
    (fee : Ptr) (restricted : Bool) :
    ∃ t, Effort s t p ∧ draft d p slot a cash frac prior fee q l buy restricted reduce s =
      PlacementBudgetRead.output t (PlacementPreview.reserve cash.toNat frac.toNat prior.toNat
        pre post x qty limit fee.toNat gen restricted reduce) := by
  have request : PlacementDraftBounds.Request x qty l.toNat := by
    have ⟨nz,lo,hi,_,cap,_⟩ := PlacementPreview.scale scope
    simp only [dimensions,Bool.and_eq_true,List.all_eq_true] at scope
    unfold Portfolio.priceLimit at cap
    unfold quantum at atLimit
    exact ⟨scope.2 x (by simp),nz,by omega,by omega⟩
  have small : Space d := by unfold Space at *;omega
  have layout : Layout d slot a := by
    obtain ⟨_,_,_,_⟩ := data.area
    constructor <;> omega
  obtain ⟨u,fr,op⟩ := PlacementDraftCheck.run small layout data.fields room above request lots
  have keep : Effort s u p :=
    ⟨fr.level,fr.use,fun j ge => fr.keep j (by omega),fr.quiet⟩
  rw [atLimit] at op
  by_cases ok : previewOK x qty limit = true
  · rw [ite_eq_left ok] at op
    obtain ⟨v,fr2,done⟩ := PlacementSelected.run h (preserved h sep fr balance) (PlacementPreviewFold.transfer keep data)
      ⟨scope,ok,dir,live⟩ lots atLimit fee restricted
    rw [draft,bind op]
    refine ⟨v,⟨?_,?_,fun j hi => (fr2.tail.keep j hi).trans (keep.keep j hi),
      fr2.quiet.trans fr.quiet⟩,done⟩
    · rw [fr2.level];exact fr.level
    · rw [fr2.level];exact fr.use
  · rw [ite_eq_right ok] at op
    refine ⟨u,keep,?_⟩
    rw [draft,refused op]
    simp [PlacementPreview.reserve,guard,scope,ok,PlacementBudgetRead.output]
    rfl

end Program.PlacementMarketDraft
