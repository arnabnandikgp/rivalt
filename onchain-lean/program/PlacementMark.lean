import PlacementTotals
import PlacementBudgetRead

namespace Program.PlacementMark
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (Fits Apart value Stored)
open WideDivide (pack)
open Portfolio (Row quantum)
open CollectSequence (bind)
open PlacementTotals (marked weighted)
variable {s : SvmState} {p i n price rate : Ptr} {x : Row} {short : Bool}

theorem toPrice (z : Nat) (small : z < 2^64) :
    z * 1000000 = pack ((z : Int)*quantum) := by
  have cap : z * 1000000 < 2^128 := by omega
  have upper : ((z * 1000000 : Nat) : Int) < 2^128 := Int.ofNat_lt.mpr cap
  change z * 1000000 = pack ((z : Int)*((1000000 : Nat) : Int))
  rw [← Int.natCast_mul,pack,Int.emod_eq_of_lt (Int.natCast_nonneg _) upper,Int.toNat_natCast]

theorem mark (fit : Fits p) (room : Fits i) (sep : Apart p i)
    (index : FundSigned.signed (value s i) = x.index)
    (m : (price.toNat : Int)*quantum = x.price)
    (size : n.toNat = x.leg.q.natAbs) (sign : short = true ↔ x.leg.q < 0) :
    WideOperation.Writes s (marked p i n price short) p (pack (x.leg.q*(x.price-x.index))) := by
  obtain ⟨u,a,raw⟩ := WideOperation.product s fit price 1000000
  have scaled : price.toNat * (1000000:Ptr).toNat = pack x.price := by
    rw [← m]
    exact toPrice price.toNat price.toNat_lt
  obtain ⟨v,b,spread⟩ := WideOperation.sub u fit p i
  rw [raw.eq,scaled,raw.other room sep,CollectPending.packed _ _ index,
    CollectAmounts.difference] at spread
  obtain ⟨t,c,out⟩ := WideOperation.times v fit p n
  rw [spread.eq,FundSigned.product] at out
  have all := (raw.append spread).append out
  rw [WideOperation.Writes,marked,bind a,bind b,bind c,← CollectAmounts.flip _ _ _ _ size sign]
  cases short
  · exact ⟨t,rfl,all⟩
  · obtain ⟨w,d,last⟩ := WideOperation.negate t fit p
    rw [out.eq,CollectAmounts.opposite] at last
    exact ⟨w,d,all.append last⟩

theorem weight (s : SvmState) (fit : Fits p) (n price rate : Ptr)
    (bound : n.toNat*price.toNat*rate.toNat < 2^128) :
    WideOperation.Writes s (weighted p n price rate) p (n.toNat*price.toNat*rate.toNat) := by
  obtain ⟨u,a,raw⟩ := WideOperation.product s fit n price
  obtain ⟨t,b,out⟩ := WideOperation.times u fit p rate
  rw [raw.eq,Nat.mod_eq_of_lt bound] at out
  rw [WideOperation.Writes,weighted,bind a]
  exact ⟨t,b,raw.append out⟩

theorem limits (ok : PlacementPreview.sound x = true) :
    (Rivalt.Risk.claim x.leg x.price x.index).natAbs ≤ 5*10^32 ∧ PlacementLoss.loss x ≤ 5*10^32 := by
  obtain ⟨leg,rates⟩ := PlacementPreview.soundIff.mp ok
  have q := ((CollectLeg.valid _).mp leg).1
  simp only [Portfolio.validLeg,List.all_cons,List.all_nil,Portfolio.within,
    Portfolio.coefficientLimit,Bool.and_eq_true,decide_eq_true_eq] at leg
  simp only [CollectRow.Rates,Portfolio.within,Portfolio.priceLimit,Portfolio.quantum,
    Bool.and_eq_true,decide_eq_true_eq] at rates
  have m := Nat.mul_le_mul q (by omega : x.price.natAbs ≤ 10^21)
  have i := Nat.mul_le_mul q (by omega : x.index.natAbs ≤ 10^21)
  rw [← Int.natAbs_mul] at m i
  unfold PlacementLoss.loss Rivalt.Risk.claim
  omega

end Program.PlacementMark
