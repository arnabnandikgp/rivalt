import CollectConnect
import CollectAdmission

namespace Program.CollectContribution
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio WideMemory GovernInput FundScratch
open WideDivide (pack)
open CollectAmounts

/-! One admitted row contributes exact debt, unrounded initial
margin and the magnitude of its loss after settling realized debt. -/
def claim (x : Row) := Risk.claim (settled x) x.price x.index

def price (x : Row) := x.price.toNat / 1000000

def gross (x : Row) := x.leg.q.natAbs * price x

def weight (x : Row) := gross x * x.initial.toNat

def loss (x : Row) := (-(claim x)).toNat

variable {x : Row}

theorem pieces (h : Portfolio.valid x = true) :
    Admitted x ∧ CollectRow.Rates x ∧ within (pending x) coefficientLimit = true := by
  simp only [Portfolio.valid,Bool.and_eq_true,decide_eq_true_eq] at h
  unfold CollectRow.Rates
  exact ⟨⟨by grind,by grind⟩,by grind,by grind⟩

theorem priceScale (h : Portfolio.valid x = true) :
    0 < price x ∧ price x ≤ 10^15 ∧ (price x : Int) * quantum = x.price := by
  have rates := (pieces h).2.1
  simp only [CollectRow.Rates,priceLimit,quantum] at rates
  unfold price quantum
  omega

theorem initial (h : Portfolio.valid x = true) :
    0 ≤ x.initial ∧ x.initial ≤ 10000 := by
  have rates := (pieces h).2.1
  unfold CollectRow.Rates at rates
  omega

theorem size (h : Portfolio.valid x = true) : x.leg.q.natAbs ≤ 10^8 :=
  ((CollectLeg.valid _).mp (pieces h).1.leg).1

theorem products (h : Portfolio.valid x = true) : gross x ≤ 10^23 ∧ weight x ≤ 10^27 := by
  have g := Nat.mul_le_mul (size h) (priceScale h).2.1
  have init := initial h
  have w := Nat.mul_le_mul g (by omega : x.initial.toNat ≤ 10000)
  exact ⟨g,w⟩

theorem scaled (h : Portfolio.valid x = true) :
    (weight x : Int)*quantum = requirement x := by
  have init := initial h
  have eq : (x.initial.toNat : Int) = x.initial := by omega
  rw [weight,gross,requirement,Int.natCast_mul,Int.natCast_mul,eq,
    Int.mul_assoc,Int.mul_comm x.initial,← Int.mul_assoc,
    Int.mul_assoc (x.leg.q.natAbs : Int) _ quantum,(priceScale h).2.2]

theorem marked (h : Portfolio.valid x = true) :
    (if x.leg.q < 0 then -((gross x : Int)*quantum) else (gross x : Int)*quantum) =
      x.leg.q * x.price := by
  rw [gross,Int.natCast_mul,Int.mul_assoc,(priceScale h).2.2]
  split
  · rw [← Int.neg_mul,show -(x.leg.q.natAbs : Int) = x.leg.q by omega]
  · rw [show (x.leg.q.natAbs : Int) = x.leg.q by omega]

theorem afterSettlement (x : Row) :
    claim x = x.leg.q*x.price - x.leg.basis + max 0 (net x) := by
  simp only [claim,Risk.claim,settled,net]
  omega

theorem bounds (h : Portfolio.valid x = true) :
    0 ≤ due x ∧ due x ≤ 2*10^32 ∧ (claim x).natAbs ≤ 4*10^32 ∧ loss x ≤ 4*10^32 := by
  obtain ⟨adm,rates,f⟩ := pieces h
  have v := adm.leg
  simp only [validLeg,List.all_cons,List.all_nil,within,coefficientLimit,Bool.and_eq_true,
    decide_eq_true_eq] at v f
  have top : x.price.natAbs ≤ 10^21 := by
    unfold CollectRow.Rates priceLimit quantum at rates
    omega
  have pr : (x.leg.q*x.price).natAbs ≤ 10^29 := by
    rw [Int.natAbs_mul]
    have eq := Nat.mul_le_mul (size h) top
    exact eq
  unfold loss
  rw [afterSettlement]
  unfold due net
  omega

theorem sign (x : Row) : (loss x : Int) = -min (claim x) 0 := by
  unfold loss
  omega

end Program.CollectContribution
