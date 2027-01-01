import PlacementCostBound

namespace Program.PlacementCostModel
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementCostBound (difference slippage weighted amount)
open Portfolio (Row unit quantum requirement)
open RestingPrice (risk delta extra rounded others)
open Rivalt.Cash (atoms)
open CollectCeiling (charge)

def empty (market : UInt32) (m r : Nat) (idx mm : Int) : Row :=
  ⟨market,⟨0,0,0,0,0⟩,(m : Int)*quantum,idx,r,mm⟩

def signed (q : Nat) (buy : Bool) : Int := if buy then q else -(q : Int)

theorem positive (q : Nat) (x : Int) :
    max 0 ((q : Int)*(x*quantum)) = (q : Int)*max 0 x*quantum := by
  rw [Int.mul_assoc]
  by_cases h : 0 ≤ x
  · rw [Int.max_eq_right h,Int.max_eq_right (Int.mul_nonneg (by omega) (Int.mul_nonneg h (by decide)))]
  · have neg : (q : Int) * (x*quantum) ≤ 0 := by
      have := Int.mul_nonneg (show 0 ≤ (q : Int) by omega)
        (Int.mul_nonneg (show 0 ≤ -x by omega) (show 0 ≤ quantum by decide))
      rw [Int.neg_mul,Int.mul_neg] at this
      omega
    rw [Int.max_eq_left neg,Int.max_eq_left (by omega : x ≤ 0),Int.zero_mul,Int.mul_zero]

theorem adverse (market : UInt32) (q m l r : Nat) (idx mm : Int) (buy : Bool) :
    delta (empty market m r idx mm) (signed q buy) ((l : Int)*quantum) =
      (slippage q m l buy : Int)*quantum := by
  have eq (a : Int) : max 0 (0 - min (0+a) 0) = max 0 (-a) := by omega
  have cut (a b : Nat) : max 0 ((a : Int) - b) = ((a-b : Nat) : Int) := by omega
  simp only [delta,empty,Rivalt.Risk.claim,Int.zero_mul,Int.sub_zero,Int.add_zero,
    show min (0:Int) 0 = 0 by rfl,eq,← Int.sub_mul,slippage,Int.natCast_mul]
  cases buy
  · simp only [signed,difference,Bool.false_eq_true,ite_false,Int.neg_mul,Int.neg_neg,positive,cut]
  · simp only [signed,difference,ite_true]
    rw [← Int.mul_neg,← Int.neg_mul,Int.neg_sub,positive,cut]

theorem loss (n : Nat) :
    atoms ((n : Int)*quantum) = (charge n 1000000 : Int) := by
  unfold atoms Rivalt.Cash.scale quantum charge
  split <;> omega

theorem margin (market : UInt32) (q m r : Nat) (idx mm : Int) (buy : Bool) :
    extra (others [] []) (empty market m r idx mm) (signed q buy) =
      (charge (weighted q m r) 10000000000 : Int) := by
  have abs : (signed q buy).natAbs = q := by cases buy <;> simp [signed]
  have zero : rounded 0 = 0 := by decide
  have eq : (q : Int)*((m : Int)*quantum)*r = (weighted q m r : Int)*quantum := by
    simp only [weighted,Int.natCast_mul]
    ac_rfl
  simp only [extra,others,empty,requirement,List.map_nil,List.sum_nil,
    Int.zero_add,Int.natAbs_zero,Int.natCast_zero,Int.zero_mul,abs,eq,zero,Int.sub_zero]
  have chargeEq : rounded ((weighted q m r : Int)*quantum) =
      (charge (weighted q m r) 10000000000 : Int) := (CollectCeiling.margin _).symm
  rw [chargeEq,Int.max_eq_right (by omega)]

theorem exact (market : UInt32) (q m l r : Nat) (idx mm funds prior : Int) (buy : Bool) :
    let x := empty market m r idx mm
    PlacementFunding.increase funds prior [x]
      [PlacementPreview.proposed x (signed q buy) ((l : Int)*quantum)] =
      (amount q m l r buy : Int) := by
  let x := empty market m r idx mm
  refine (RestingPrice.exactRisk (pre := []) (post := []) (x := x) (qty := signed q buy)
    (limit := (l : Int)*quantum) (funded := funds) (reserved := prior)
    (realized := PlacementPreview.realized x.leg (signed q buy) ((l : Int)*quantum))).trans ?_
  unfold x
  rw [risk,margin,adverse,loss,amount,Int.natCast_add]

end Program.PlacementCostModel
