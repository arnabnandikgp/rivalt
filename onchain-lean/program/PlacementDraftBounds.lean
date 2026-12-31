import PlacementDraftFund

namespace Program.PlacementDraftBounds
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row validLeg priceLimit quantum pending)
open PlacementPreview (sound realized proposed)
open Rivalt.Risk (Leg)
open PlacementPortion (numerator allocated)
variable {x : Row} {qty : Int} {m : Nat}

structure Request (x : Row) (qty : Int) (m : Nat) : Prop where
  valid : sound x = true
  live : qty ≠ 0
  lots : qty.natAbs ≤ 10^8
  price : m ≤ 10^15

theorem allocatedLimit {v : Int} {k n : Nat} (small : v.natAbs ≤ 10^29) (count : k ≤ 10^8)
    (short : Bool) : (allocated v k n short).natAbs ≤ (10^31+1)*1000000 := by
  have h := Nat.mul_le_mul (by omega : v.natAbs/1000000 ≤ 10^23) count
  have bound : numerator v k / n ≤ 10^31 := Nat.le_trans (Nat.div_le_self _ _) h
  have nonneg := Int.natCast_nonneg (numerator v k / n)
  simp only [allocated,quantum]
  split
  · omega
  · split <;> omega

theorem trade (req : Request x qty m) :
    (realized x.leg qty ((m : Int)*quantum)).natAbs ≤ 2*10^37 := by
  by_cases opposite : x.leg.q*qty < 0
  · have valid := (PlacementPreview.soundIff.mp req.valid).1
    let k := min qty.natAbs x.leg.q.natAbs
    have small : k ≤ 10^8 := Nat.le_trans (Nat.min_le_left ..) req.lots
    have lim := allocatedLimit (n := x.leg.q.natAbs) (PlacementCloseRun.basisBound valid)
      small (decide (x.leg.q < 0))
    have mul := Nat.mul_le_mul small req.price
    have range : 0 ≤ (k : Int)*m ∧ (k : Int)*m ≤ 10^23 := by rw [← Int.natCast_mul];omega
    rw [PlacementRealized.close valid (decide_eq_true_iff (p:=x.leg.q < 0)) opposite m]
    unfold k at lim range
    unfold quantum
    split <;> omega
  · simp [realized,opposite]

structure Fits (l : Leg) : Prop where
  basis : l.basis.natAbs < 2^127
  trading : l.trading.natAbs < 2^127
  funding : l.funding.natAbs < 2^127
  checkpoint : l.checkpoint.natAbs < 2^127

theorem fit (req : Request x qty m) : Fits (proposed x qty ((m : Int)*quantum)).leg := by
  obtain ⟨valid,rates⟩ := PlacementPreview.soundIff.mp req.valid
  have old := PlacementCloseRun.basisBound valid
  have q := ((CollectLeg.valid _).mp valid).1
  have idx : x.index.natAbs ≤ 10^21 := by
    simp only [CollectRow.Rates,Portfolio.within,priceLimit,Bool.and_eq_true,
      decide_eq_true_eq] at rates
    omega
  have price : ((m : Int)*quantum).natAbs ≤ 10^21 := by
    have := req.price;unfold quantum;omega
  have gross := Nat.mul_le_mul req.lots price
  have checkpoint := Nat.mul_le_mul (show (x.leg.q+qty).natAbs ≤ 2*10^8 by
    have := req.lots;omega) idx
  rw [← Int.natAbs_mul] at gross checkpoint
  have realizedBound := trade req
  have index : Portfolio.within x.index priceLimit = true := rates.2.2.2.1
  have pendingBound := (CollectAmounts.limits ⟨valid,index⟩).2.1
  have tr := ((CollectLeg.valid _).mp valid).2.1
  simp only [Portfolio.within,Portfolio.coefficientLimit,Bool.and_eq_true,
    decide_eq_true_eq] at tr
  constructor <;> simp only [proposed,RestingPrice.preview,Rivalt.Risk.trade]
  · omega
  · omega
  · exact pendingBound
  · omega

end Program.PlacementDraftBounds
