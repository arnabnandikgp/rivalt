import PlacementDraftCheck

namespace Program.PlacementPreviewFold
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame)
open PlacementExposure (Reads)
open PlacementDraftCheck (Effort)
open PlacementCostModel (signed)
open PlacementFold (Table)
open Portfolio (Row quantum)
open PlacementPreview (dimensions previewOK)
open CollectSequence (bind refused)
variable {s t : SvmState} {p slot a cash frac prior q l : Ptr} {x : Row}
    {xs pre post : List Row} {refs : List (Ptr × Ptr)} {qty limit gen : Int} {buy reduce : Bool}

theorem transfer (step : Effort s t p) (data : Reads s p slot a x) : Reads t p slot a x := by
  obtain ⟨_,_,_,_⟩ := data.area
  have q : (slot+4).toNat = slot.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  have r : (a+181).toNat = a.toNat+181 := u64_add_ofNat_toNat_noWrap (k:=181) (by omega)
  have m : (a+135).toNat = a.toNat+135 := u64_add_ofNat_toNat_noWrap (k:=135) (by omega)
  have i : (a+177).toNat = a.toNat+177 := u64_add_ofNat_toNat_noWrap (k:=177) (by omega)
  have j : (a+177+1).toNat = (a+177).toNat+1 := u64_add_ofNat_toNat_noWrap (k:=1) (by omega)
  have word (v : Ptr) (lo : p.toNat+96 ≤ v.toNat) (hi : v.toNat+8 ≤ 2^64) :
      t.readU64 v = s.readU64 v :=
    MemBytes.readU64_of_mem_eq hi (fun j h _ => step.keep j (by omega))
  have same (v : Ptr) (lo : p.toNat+96 ≤ v.toNat) (hi : v.toNat+16 ≤ 2^64) :
      WideMemory.value t v = WideMemory.value s v :=
    WideMemory.unchanged hi (fun j h _ => step.keep j (by omega))
  have field (k : Nat) (le : k ≤ 60) :
      WideMemory.value t (slot+UInt64.ofNat k) = WideMemory.value s (slot+UInt64.ofNat k) := by
    have off : (slot+UInt64.ofNat k).toNat = slot.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
    exact same _ (by omega) (by omega)
  refine ⟨data.area,⟨?_,?_⟩,?_,?_⟩
  · rw [← data.fields.leg,CollectLeg.leg,word _ (by omega) (by omega)]
    erw [field 12 (by decide),field 44 (by decide),field 60 (by decide),field 28 (by decide)]
    rfl
  · rw [same _ (by omega) (by omega),data.fields.index]
  · rw [word _ (by omega) (by omega),data.price]
  · rw [← data.rate,SvmState.readU16,SvmState.readU16,step.keep (a+177) (by omega),
      step.keep (a+177+1) (by omega)]

theorem table (step : Effort s t p) (layout : Table s p refs xs) : Table t p refs xs := by
  induction layout with
  | empty => exact .empty
  | cons row _ ih => exact .cons (transfer step row) ih

def price (refs : List (Ptr × Ptr)) (p slot a cash frac prior fee q l : Ptr)
    (buy restricted reduce : Bool) : SolanaM Ptr := do
  PlacementDraft.check p slot a q l buy
  PlacementFold.price refs p slot a cash frac prior fee q l buy restricted reduce

theorem run (h : Space p) (layout : Table s p refs (pre ++ post))
    (data : Reads s p slot a x) (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ p.toNat)
    (scope : dimensions (pre ++ x::post) cash.toNat frac.toNat prior.toNat qty limit = true)
    (dir : reduce = true → x.leg.q*qty < 0 ∧ qty.natAbs ≤ x.leg.q.natAbs) (live : 0 < gen)
    (lots : signed q.toNat buy = qty) (atLimit : (l.toNat : Int)*quantum = limit)
    (fee : Ptr) (restricted : Bool) :
    ∃ t, Effort s t p ∧ price refs p slot a cash frac prior fee q l buy restricted reduce s =
      PlacementBudgetRead.output t (PlacementPreview.reserve cash.toNat frac.toNat prior.toNat
        pre post x qty limit fee.toNat gen restricted reduce) := by
  have request : PlacementDraftBounds.Request x qty l.toNat := by
    have ⟨nz,lo,hi,_,cap,_⟩ := PlacementPreview.scale scope
    simp only [dimensions,Bool.and_eq_true,List.all_eq_true] at scope
    unfold Portfolio.priceLimit at cap
    unfold quantum at atLimit
    exact ⟨scope.2 x (by simp),nz,by omega,by omega⟩
  obtain ⟨u,fr,op⟩ := PlacementDraftCheck.run h data.area data.fields room above request lots
  rw [atLimit] at op
  by_cases ok : previewOK x qty limit = true
  · rw [ite_eq_left ok] at op
    obtain ⟨v,fr2,done⟩ := PlacementFold.run h (table fr layout) (transfer fr data)
      ⟨scope,ok,dir,live⟩ lots atLimit fee restricted
    rw [price,bind op]
    refine ⟨v,⟨?_,?_,fun j hi => (fr2.tail.keep j hi).trans (fr.keep j hi),
      fr2.quiet.trans fr.quiet⟩,done⟩
    · rw [fr2.level];exact fr.level
    · rw [fr2.level];exact fr.use
  · rw [ite_eq_right ok] at op
    refine ⟨u,fr,?_⟩
    rw [price,refused op]
    simp [PlacementPreview.reserve,guard,scope,ok,PlacementBudgetRead.output]
    rfl

end Program.PlacementPreviewFold
