import PackedApproval
import RestingBasis

namespace Program.PlacementPreview
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row within quantum priceLimit unit validLeg pending sorted coefficientLimit)
open RestingPrice (preview eligible)
open RestingAdmission (cap)
open Rivalt.Risk (Leg trade claim)
variable {pre post : List Row} {x : Row}
    {cash fraction reserved qty price fee gen next : Int} {restricted reduce : Bool}

/-- Work in index ticks. A closing slice rounds execution down and
allocated basis up, both at the external price quantum. Division with
a positive denominator floors negative numerators in Lean. -/
def realized (l : Leg) (qty price : Int) : Int :=
  let size := (qty.natAbs : Int)
  let old := (l.q.natAbs : Int)
  let closed := min size old
  if l.q*qty < 0 then
    ((-(qty*price) * closed) / (size*quantum) +
      (-l.basis * closed) / (old*quantum)) * quantum
  else 0

def proposed (x : Row) (qty price : Int) : Row :=
  preview x qty price (realized x.leg qty price)

def sound (x : Row) : Bool :=
  validLeg x.leg && quantum ≤ x.price && x.price ≤ priceLimit && x.price % quantum == 0 &&
    within x.index priceLimit && 0 ≤ x.maintenance && x.maintenance < 10000 &&
    x.maintenance ≤ x.initial && x.initial ≤ 10000

def dimensions (xs : List Row) (cash fraction reserved qty price : Int) : Bool :=
  0 ≤ cash && cash ≤ cap && 0 ≤ fraction && fraction < unit &&
  cash*unit + fraction ≤ cap*unit && 0 ≤ reserved && reserved ≤ cash &&
  qty != 0 && within qty 100000000 && quantum ≤ price && price ≤ priceLimit &&
  price % quantum == 0 && xs.length ≤ 16 && sorted xs && xs.all sound

def previewOK (x : Row) (qty price : Int) : Bool :=
  within (pending x) coefficientLimit && validLeg (proposed x qty price).leg

def reserve (cash fraction reserved : Int) (pre post : List Row) (x : Row)
    (qty price fee gen : Int) (restricted reduce : Bool) : Option Int := do
  guard (dimensions (pre ++ x::post) cash fraction reserved qty price)
  guard (previewOK x qty price)
  RestingBasis.decideOrder cash fraction reserved pre post x qty price fee gen restricted reduce

theorem value : claim (proposed x qty price).leg x.price x.index =
    claim x.leg x.price x.index + qty*(x.price-price) := RestingPrice.mark

theorem soundIff : sound x = true ↔ validLeg x.leg = true ∧ CollectRow.Rates x := by
  simp only [sound,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,CollectRow.Rates,and_assoc]

theorem scale (ok : dimensions (pre ++ x::post) cash fraction reserved qty price = true) :
    qty ≠ 0 ∧ -100000000 ≤ qty ∧ qty ≤ 100000000 ∧
    quantum ≤ price ∧ price ≤ priceLimit ∧ price % quantum = 0 ∧
    0 ≤ reserved ∧ reserved*unit ≤ cash*unit + fraction ∧ cash*unit + fraction ≤ cap*unit := by
  simp only [dimensions,within,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,bne_iff_ne,
    unit,cap] at *
  omega

theorem reserveIff :
    reserve cash fraction reserved pre post x qty price fee gen restricted reduce = some next ↔
      dimensions (pre ++ x::post) cash fraction reserved qty price = true ∧
      previewOK x qty price = true ∧
      (reduce = true → x.leg.q*qty < 0 ∧ qty.natAbs ≤ x.leg.q.natAbs) ∧
      RestingAdmission.reserve cash fraction reserved pre post x qty price fee gen
        restricted reduce = some next := by
  simp only [reserve,guard]
  by_cases fit : dimensions (pre ++ x::post) cash fraction reserved qty price = true
  · by_cases good : previewOK x qty price = true
    · simp [fit,good,RestingBasis.decision]
    · simp [fit,good];intro h;contradiction
  · simp [fit];intro h;contradiction

/-- The two Euclidean divisions are the execution floor and basis
ceiling, including when the old basis is negative. The resulting
difference is an exact multiple of the price quantum. -/
theorem rounding (l : Leg) (opposite : l.q*qty < 0) :
    let size := (qty.natAbs : Int)
    let old := (l.q.natAbs : Int)
    let closed := min size old
    let a := -(qty*price) * closed
    let b := l.basis * closed
    ∃ execution cost : Int,
      execution * (size*quantum) ≤ a ∧ a < (execution+1) * (size*quantum) ∧
      (cost-1) * (old*quantum) < b ∧ b ≤ cost * (old*quantum) ∧
      realized l qty price = (execution-cost)*quantum := by
  have live : l.q ≠ 0 := by intro h;rw [h,Int.zero_mul] at opposite;omega
  have move : qty ≠ 0 := by intro h;rw [h,Int.mul_zero] at opposite;omega
  let size := (qty.natAbs : Int)
  let old := (l.q.natAbs : Int)
  let a := -(qty*price) * min size old
  let b := l.basis * min size old
  have left := Rivalt.Risk.signedFloor a (size*quantum) (by unfold size quantum;omega)
  have right := Rivalt.Risk.signedFloor (-b) (old*quantum) (by unfold old quantum;omega)
  refine ⟨a / (size*quantum), -((-b) / (old*quantum)),left.1,left.2.1,?_,?_,?_⟩
  · rw [show -(-b / (old*quantum))-1 = -((-b)/(old*quantum)+1) by omega,Int.neg_mul]
    exact Int.neg_lt_neg_iff.mp (by simpa only [Int.neg_neg] using right.2.1)
  · rw [Int.neg_mul]
    exact Int.neg_le_neg_iff.mp (by simpa only [Int.neg_neg] using right.1)
  · simp only [realized,ite_eq_left opposite,a,b,size,old,Int.sub_neg,Int.neg_mul]

end Program.PlacementPreview
