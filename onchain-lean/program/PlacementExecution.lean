import PlacementClose
import PlacementRealized

namespace Program.PlacementExecution
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (Fits Stored value)
open WideDivide (pack)
open Portfolio (quantum)
open PlacementClose (ticks)
open CollectSequence (bind)
variable {s : SvmState} {p n q m : Ptr} {short buy : Bool} {old qty : Int}

theorem amount (s : SvmState) (fit : Fits p) (q m : Ptr) (short : Bool) :
    WideOperation.Writes s (ticks p q m short) p
      (pack ((if short then -((q.toNat : Int)*m.toNat) else (q.toNat : Int)*m.toNat) *
        quantum)) := by
  obtain ⟨u,a,raw⟩ := WideOperation.product s fit q m
  have bound : q.toNat*m.toNat < 2^128 := by
    rw [← raw.eq]
    exact WideMemory.size _ _
  have eq : value u p = pack ((q.toNat : Int)*m.toNat) := by
    have upper : ((q.toNat*m.toNat : Nat) : Int) < 2^128 := Int.ofNat_lt.mpr bound
    rw [raw.eq,← Int.natCast_mul,pack,Int.emod_eq_of_lt (Int.natCast_nonneg _) upper,
      Int.toNat_natCast]
  obtain ⟨v,b,out⟩ := WideOperation.times u fit p 1000000
  rw [eq,FundSigned.product,show ((1000000:Ptr).toNat : Int) = quantum by rfl] at out
  rw [WideOperation.Writes,ticks,bind a,bind b]
  cases short
  · exact ⟨v,rfl,raw.append out⟩
  · obtain ⟨t,c,last⟩ := WideOperation.negate v fit p
    rw [out.eq,CollectAmounts.opposite,← Int.neg_mul] at last
    exact ⟨t,c,(raw.append out).append last⟩

theorem crossing (size : n.toNat = old.natAbs) (sign : short = true ↔ old < 0)
    (nonzero : qty ≠ 0) (side : buy = true ↔ 0 < qty) :
    (n != 0 && short == buy) = true ↔ old*qty < 0 := by
  have occupied : n ≠ 0 ↔ old ≠ 0 := by
    rw [Ne,← UInt64.toNat_inj,UInt64.toNat_zero]
    omega
  rw [Bool.and_eq_true,bne_iff_ne,occupied,beq_iff_eq]
  constructor
  · rintro ⟨oldLive,rfl⟩
    cases short
    · simp at sign side
      exact Int.mul_neg_of_pos_of_neg (by omega) (by omega)
    · simp at sign side
      exact Int.mul_neg_of_neg_of_pos sign side
  · intro negative
    have oldLive : old ≠ 0 := by intro zero;rw [zero,Int.zero_mul] at negative;omega
    refine ⟨oldLive,?_⟩
    cases short <;> cases buy <;> simp at sign side ⊢
    · have := Int.mul_nonneg (show 0 ≤ old by omega) (show 0 ≤ qty by omega)
      omega
    · have := Int.mul_nonneg_of_nonpos_of_nonpos (show old ≤ 0 by omega)
        (show qty ≤ 0 by omega)
      omega

theorem minimum (size : n.toNat = old.natAbs) (lots : q.toNat = qty.natAbs) :
    (if q < n then q else n).toNat = min qty.natAbs old.natAbs := by
  simp only [UInt64.lt_iff_toNat_lt]
  split <;> omega

end Program.PlacementExecution
