import PlacementIndividualAliasSibling
import PlacementCrossPrefix

namespace Program.PlacementIndividualAliasVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasWindow (Window)
open CollectView (Effect)
open CollectRows (Book)
open PlacementCrossFrame (Frame)
open CollectSerialized (slot)
open Portfolio (Row)
open PlacementPreview (sound)
open PlacementAppend (Balance)
variable {b : Book} {ys : List Row} {risk : Raw} {target : Ptr}

open PlacementIndividualAliasBase (Base Rows high)
open PlacementCrossPosition (valid position cost price)

open PlacementCrossFlag (restrict idle clear)
open PlacementCrossSibling (handle record)

open PlacementCrossVisit (ordinal step branch select)
open PlacementCrossPrefix (spent)

theorem address (site : Base s t p xs len b m) (cap : i < 16) :
    inputAddr (PlacementInsert.ptr b.p (ordinal i)) 96 t = .ok (slot b.p i) t := by
  have low := site.above
  have top := site.margin.fits
  have size := site.size
  have pos : (slot b.p i).toNat = b.p.toNat+(154+96*i) := u64_add_ofNat_toNat_noWrap (by omega)
  have eq : PlacementInsert.ptr b.p (ordinal i) = slot b.p i := by
    rw [slot,UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc]
    rfl
  rw [eq]
  exact inputAddr_ok (by omega) (by change (slot b.p i).toNat+96 < 2^64;omega) t

theorem split (site : Base s t p xs len b m)
    (target : Ptr) (cap : i < 16) :
    PlacementMarkets.visit b.ctx b.p target (ordinal i) t = step b target i t := by
  have zero : ordinal i > 0 ↔ (i != 0) = true := by
    rw [ordinal,gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_zero,UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt (by omega),bne_iff_ne];omega
  rw [PlacementMarkets.visit,bind (address site cap),step,← select,CollectGroup.ordered]
  by_cases pos : ordinal i > 0
  · rw [ite_eq_left pos,ite_eq_left (zero.mp pos)]
    simp only [GovernRole.assoc]
    rfl
  · rw [ite_eq_right pos,ite_eq_right (mt zero.mpr pos),CreateInvoke.pureBind]
    rfl

theorem order (ok : CollectGroup.ordered (slot b.p i) i t = .ok () u) :
    u = t := by
  unfold CollectGroup.ordered at ok
  split at ok
  · simp only [bind_ok_iff,loadU32_ok_iff,require_ok_iff] at ok
    grind
  · cases ok;rfl

theorem visit (h : Base s t p xs len b m) (old : Rows t b i ys) (cap : i < 16)
    (room : 240 ≤ t.stackSp.toNat)
    (op : PlacementMarkets.visit b.ctx b.p target (ordinal i) t = .ok () u) :
    ∃ zs, Base s u p xs len b (m+(if target = ordinal i then cost b i else 192+cost b i)) ∧
      Rows u b (i+1) zs := by
  rw [split h target cap,step,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨v,sorted,rest⟩ := op
  have same := order sorted
  subst v
  by_cases selected : target = ordinal i
  · rw [ite_eq_left selected] at rest ⊢
    obtain ⟨_,next,rows,_⟩ := PlacementIndividualAliasPosition.checked h old (by omega) cap rest
    exact ⟨ys,next,rows.sums,rows.valid,Nat.le.step rows.limit⟩
  · rw [ite_eq_right selected,← Nat.add_assoc]
    rw [ite_eq_right selected] at rest
    exact PlacementIndividualAliasSibling.sibling h old cap room rest

end Program.PlacementIndividualAliasVisit
