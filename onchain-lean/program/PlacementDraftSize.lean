import PlacementDraft
import PlacementCloseRun

namespace Program.PlacementDraftSize
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementDraft (short post)
open PlacementCostModel (signed)
open Portfolio (Row quantum)
open WideMemory (value Fits)
open WideDivide (pack)
open CollectSequence (bind)
variable {s : SvmState} {p a q lots : Ptr} {x : Row} {qty : Int} {buy : Bool}

theorem size (q : Ptr) :
    (PlacementPortfolio.size q).toNat = q.toBitVec.toInt.natAbs ∧
      (short q = true ↔ q.toBitVec.toInt < 0) := by
  simpa only [CollectLeg.size,CollectLeg.short,short,decide_eq_true_eq,PlacementPortfolio.size]
    using CollectLeg.quantity q

theorem direction (sized : signed lots.toNat buy = qty) (live : qty ≠ 0) :
    lots.toNat = qty.natAbs ∧ (buy = true ↔ 0 < qty) := by
  cases buy <;> simp [signed] at sized ⊢ <;> omega

theorem result (q lots : Ptr) (buy : Bool)
    (old : q.toBitVec.toInt.natAbs ≤ 100000000) (cap : lots.toNat ≤ 100000000) :
    (post q lots buy).toBitVec.toInt = q.toBitVec.toInt + signed lots.toNat buy := by
  have := q.toNat_lt
  cases buy <;> simp only [post,signed,ite_true,Bool.false_eq_true,ite_false,
    BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec,UInt64.toNat_add,UInt64.toNat_sub] at *
  all_goals split at old <;> split <;> omega

theorem checkpoint (fit : Fits p) (idx : FundSigned.signed (value s (a+181)) = x.index)
    (q : Ptr) :
    WideOperation.Writes s (PlacementDraft.checkpoint p a q) p
      (pack (q.toBitVec.toInt * x.index)) := by
  obtain ⟨u,op,prod⟩ := WideOperation.times s fit (a+181) (PlacementPortfolio.size q)
  rw [CollectPending.packed _ _ idx,FundSigned.product] at prod
  have eq := CollectAmounts.flip x.index _ _ _ (size q).1 (size q).2
  rw [← eq,WideOperation.Writes,PlacementDraft.checkpoint,bind op]
  split
  · obtain ⟨t,last,out⟩ := WideOperation.negate u fit p
    rw [prod.eq,CollectAmounts.opposite] at out
    exact ⟨t,last,prod.append out⟩
  · exact ⟨u,rfl,prod⟩

end Program.PlacementDraftSize
