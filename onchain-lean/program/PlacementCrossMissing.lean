import PlacementCrossResult

namespace Program.PlacementCrossMissing
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementCrossPrefix (Built)
open PlacementCrossPrepare (Input width)
open CollectSequence (bind refused)
open CollectSerialized (slot)
variable {b : Book} {s t u : SvmState} {target margin record listing : Ptr} {mid : UInt32}

/-- The second case requires a good state record because the program
authenticates it before trying the missing risk witness. -/
def Missing (b : Book) :=
  RiskWire.lookup b.xs (b.keys 0).state = none ∨
  (∃ st, RiskWire.lookup b.xs (b.keys 0).state = some st ∧
    CollectPath.Valid b.e st (b.keys 0).market ∧ RiskWire.lookup b.xs (b.keys 0).risk = none)

theorem failed (h : Input b s margin record listing target mid) (first : target ≠ 0)
    (nonempty : 0 < PlaceIndex.count b.m) (base : Built b target s 0 t) (miss : Missing b) :
    ∃ u n, Collect.snapshot b.ctx (slot b.p 0) t = .err 6027 u ∧
      (n = 152 ∨ n = 192) ∧ PlacementCrossFrame.Frame b t u n := by
  have map := h.init.mapping 0 nonempty first t base
  have site := base.current.site
  have size := h.init.space
  have level : t.stackSp.toNat + 0 = s.stackSp.toNat := base.frame.level
  rcases miss with no | ⟨st,one,valid,two⟩
  · obtain ⟨u,op,fr⟩ := PlacementCrossSnapshot.missing site (by omega) map no
    exact ⟨u,152,op,.inl rfl,PlacementCrossFrame.Frame.lookup (CollectView.same fr b.ctx)⟩
  · obtain ⟨_,_,found⟩ := CollectState.fetch site.view map.runtime (by omega) site.id one
      (map.stateSize _ one)
    obtain ⟨u,err,fr⟩ := CollectRiskFind.absent site.view (by omega) found valid two
    refine ⟨u,192,?_,.inr rfl,PlacementCrossFrame.Frame.lookup fr⟩
    rw [CollectWalk.snapshot,CollectSelected.split,refused (refused err _)]

theorem visit (_h : Input b s margin record listing target mid) (first : target ≠ 0)
    (base : Built b target s 0 t) (op : Collect.snapshot b.ctx (slot b.p 0) t = .err 6027 u) :
    PlacementMarkets.visit b.ctx b.p target 0 t = .err 6027 u := by
  rw [show (0:Ptr) = PlacementCrossVisit.ordinal 0 by rfl,
    PlacementCrossVisit.split base.current.site target (by decide),PlacementCrossVisit.step,
    ite_eq_right (show target ≠ PlacementCrossVisit.ordinal 0 from first)]
  have zero : CollectGroup.ordered (slot b.p 0) 0 t = .ok () t := rfl
  rw [bind zero,PlacementCrossSibling.handle,refused op]

/-- The first sibling's missing witness wins even when a full vector
would otherwise refuse an absent target with 6011. -/
theorem prepare (h : Input b s margin record listing target mid) (first : target ≠ 0)
    (nonempty : 0 < PlaceIndex.count b.m) (miss : Missing b) :
    ∃ u n, PlacementMarkets.prepare b.ctx b.p margin record listing s = .err 6027 u ∧
      (n = 152 ∨ n = 192) ∧ PlacementCrossFrame.Frame b s u n := by
  obtain ⟨t,reset,base⟩ := PlacementCrossPrefix.start h.init
  obtain ⟨u,n,fail,length,frame⟩ := failed h first nonempty base miss
  have before : PlacementCrossFrame.Frame b s t 0 := base.frame
  have both := before.follow frame
  rw [Nat.zero_add] at both
  have pos : ¬width s b ≤ 0 := by
    rw [UInt64.le_iff_toNat_le,PlacementCrossPrepare.size h,UInt64.toNat_zero];omega
  have group : PlacementMarkets.group b.ctx b.p target (width s b) 0 t = .err 6027 u := by
    rw [PlacementMarkets.group,ite_eq_right pos,refused (visit h first base fail)]
  refine ⟨u,n,?_,length,both⟩
  rw [PlacementCrossPrepare.split h]
  have walk : PlacementCrossWalk.walk b.ctx b.p target (width s b) s = .err 6027 u := by
    rw [PlacementCrossWalk.walk,bind reset,refused group]
  rw [refused walk]

end Program.PlacementCrossMissing
