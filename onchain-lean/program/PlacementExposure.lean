import PlacementComplete
import PlacementPortfolio

namespace Program.PlacementExposure
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame Layout)
open PlacementAppend (Balance Input)
open PlacementCostModel (signed)
open PlacementPortfolio (projected sibling)
open PlacementPreview (sound proposed)
open Portfolio (Row quantum)
open CollectSequence (bind)
variable {s : SvmState} {p slot a n q m : Ptr} {short buy : Bool}
    {x : Row} {xs : List Row} {qty limit : Int}

theorem magnitude (count : n.toNat = x.leg.q.natAbs) (sign : short = true ↔ x.leg.q < 0)
    (ok : sound x = true) (cap : q.toNat ≤ 10^8) (lots : signed q.toNat buy = qty)
    (limit : Int) :
    (projected n q short buy).toNat = (proposed x qty limit).leg.q.natAbs := by
  have size := ((CollectLeg.valid _).mp (PlacementPreview.soundIff.mp ok).1).1
  change _ = (x.leg.q+qty).natAbs
  subst qty
  cases short <;> cases buy <;> simp [projected,signed,UInt64.lt_iff_toNat_lt] at sign ⊢
  all_goals first
    | omega
    | (split <;> rw [u64_sub_toNat_noWrap (by omega)] <;> omega)

structure Reads (s : SvmState) (p slot a : Ptr) (x : Row) : Prop where
  area : Layout p slot a
  fields : PlacementClaim.Fields s slot a x
  price : (s.readU64 (a+135)).toNat = CollectContribution.price x
  rate : (s.readU16 (a+177)).toNat = x.initial.toNat

theorem Reads.input (f : Reads s p slot a x) :
    Input s p slot a (PlacementPortfolio.size (s.readU64 (slot+4))) (s.readU64 (a+135))
      (s.readU16 (a+177)).toUInt64 (decide (s.readU64 (slot+4) ≥ 0x8000000000000000)) x := by
  have q : (s.readU64 (slot+4)).toBitVec.toInt = x.leg.q := by rw [← f.fields.leg];rfl
  have h := CollectLeg.quantity (s.readU64 (slot+4))
  rw [q] at h
  refine ⟨f.area,f.fields,?_,h.2,f.price,?_⟩
  · simpa only [CollectLeg.size,CollectLeg.short,decide_eq_true_eq,PlacementPortfolio.size]
      using h.1
  · rw [UInt16.toNat_toUInt64,f.rate]

theorem Reads.above {t : SvmState} (f : Reads s p slot a x) (frame : FundScratch.Tail s t (p.toNat+96)) :
    Reads t p slot a x := by
  obtain ⟨_,_,_,_⟩ := f.area
  have price : (a+135).toNat = a.toNat+135 := u64_add_ofNat_toNat_noWrap (k:=135) (by omega)
  have rate : (a+177).toNat = a.toNat+177 := u64_add_ofNat_toNat_noWrap (k:=177) (by omega)
  refine ⟨f.area,PlacementArea.fieldsAbove frame f.area f.fields,?_,?_⟩
  · rw [frame.word (by omega) (by omega),f.price]
  · rw [CollectMargin.half frame (by omega) (by omega),f.rate]

theorem Reads.move {t : SvmState} (f : Reads s p slot a x) (frame : Frame s t p) :
    Reads t p slot a x := f.above frame.tail

theorem other (h : Space p) (f : Reads s p slot a x) (before : Balance s p xs)
    (ok : ∀ y ∈ x::xs, sound y = true) (len : (x::xs).length ≤ 16) :
    ∃ t, sibling p slot a s = .ok () t ∧ Frame s t p ∧ Balance t p (x::xs) := by
  obtain ⟨t,op,fr,paid,_⟩ := PlacementAppend.step h f.input before ok len
  exact ⟨t,op,fr,paid⟩

end Program.PlacementExposure
