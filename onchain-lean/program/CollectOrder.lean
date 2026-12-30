import CollectRows

namespace Program.CollectOrder
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows

/-! The neighboring-market check is both sufficient and necessary
for extending a strictly increasing valid prefix. -/
variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}

theorem prior (h : Prefix b i rows) (read : load b i = some x) :
    Ordered b i ↔ ∀ y ∈ rows, y.market < x.market := by
  have size := h.parsed.size
  by_cases zero : i = 0
  · have empty := List.eq_nil_of_length_eq_zero (size.trans zero)
    simp [empty,Ordered,zero]
  have bound : i-1 < rows.length := by omega
  have last := market (h.parsed.member (List.getElem?_eq_getElem bound))
  rw [Ordered,or_iff_right zero,← last,← market read]
  constructor
  · intro lt y mem
    obtain ⟨j,lim,rfl⟩ := List.mem_iff_getElem.mp mem
    by_cases eq : j = i-1
    · subst j;exact lt
    exact UInt32.lt_trans ((List.pairwise_iff_getElem.mp h.sorted) j (i-1) lim bound (by omega)) lt
  · exact fun all => all _ (List.getElem_mem bound)

theorem extend (h : Prefix b i rows) (order : Ordered b i) (next : Next b i x) :
    Prefix b (i+1) (rows ++ [x]) := by
  refine ⟨(parsed ..).mpr ⟨_,x,h.parsed,next.1,rfl⟩,?_,?_⟩
  · rw [List.pairwise_append]
    refine ⟨h.sorted,by simp,?_⟩
    intro y mem z tail
    rw [List.mem_singleton.mp tail]
    exact (prior h next.1).mp order y mem
  · intro y mem
    rcases List.mem_append.mp mem with earlier | last
    · exact h.valid y earlier
    · rw [List.mem_singleton.mp last];exact next.2

theorem back (h : Prefix b (i+1) rows) :
    ∃ earlier x, Prefix b i earlier ∧ Ordered b i ∧ Next b i x ∧ rows = earlier ++ [x] := by
  obtain ⟨earlier,x,read,hit,rfl⟩ := (parsed ..).mp h.parsed
  obtain ⟨order,_,more⟩ := List.pairwise_append.mp h.sorted
  have prev : Prefix b i earlier := ⟨read,order,fun y mem =>
    h.valid y (List.mem_append.mpr (.inl mem))⟩
  exact ⟨earlier,x,prev,(prior prev hit).mpr (fun y mem => more y mem x (by simp)),
    ⟨hit,h.valid x (by simp)⟩,rfl⟩

theorem monotone (le : j ≤ i) (h : Ready b i) : Ready b j := by
  induction le with
  | refl => exact h
  | step _ ih =>
    obtain ⟨_,rows⟩ := h
    obtain ⟨_,_,prev,_⟩ := back rows
    exact ih ⟨_,prev⟩

theorem admit (h : Prefix b i rows) :
    Ready b (i+1) ↔ Ordered b i ∧ ∃ x, Next b i x := by
  constructor
  · rintro ⟨_,p⟩
    obtain ⟨_,x,_,ord,next,_⟩ := back p
    exact ⟨ord,x,next⟩
  · rintro ⟨ord,x,next⟩
    exact ⟨_,extend h ord next⟩

theorem check (site : Site s b.ctx b.p b.e b.c b.m b.xs used) (cap : i < 16) :
    FundSpec.Spec s (ordered (slot b.p i) i) (Ordered b i) (fun t => t = s) := by
  cases i with
  | zero =>
    refine ⟨fun _ => ⟨s,rfl⟩,?_⟩
    intro t ok
    change SvmStep.ok () s = SvmStep.ok () t at ok
    exact ⟨.inl rfl,(SvmStep.ok.inj ok).2.symm⟩
  | succ i =>
    have prev := CollectDirectory.index site.margin site.size (i := i) (by omega)
    have cur := CollectDirectory.index site.margin site.size cap
    have offset : slot b.p (i+1) - 96 = slot b.p i := by
      rw [slot,slot,show 154+96*(i+1) = 154+96*i+96 by omega,UInt64.ofNat_add,
        ← UInt64.add_assoc,show UInt64.ofNat 96 = 96 by rfl,UInt64.add_sub_cancel]
    rw [later,offset]
    apply FundSpec.loadThen (show loadU32 (slot b.p i) 0 s = .ok (RiskWire.marketAt b.m i) s by
      simp only [loadU32,rawLoadU32,UInt64.add_zero,prev])
    apply FundSpec.loadThen (show loadU32 (slot b.p (i+1)) 0 s = .ok (RiskWire.marketAt b.m (i+1)) s by
      simp only [loadU32,rawLoadU32,UInt64.add_zero,cur])
    exact FundSpec.check _ _ _ (by simp [Ordered])

end Program.CollectOrder
