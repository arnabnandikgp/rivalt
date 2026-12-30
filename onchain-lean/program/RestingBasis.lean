import RestingAdmission

namespace Program.RestingBasis
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (unit Row requirement)
open Rivalt.Risk (claim)
open Rivalt.Cash (atoms)
open RestingAdmission (reserve hold)
open RestingPrice (risk extra delta others)
variable {pre post : List Row} {x : Row} {qty limit reserved fee : Int}
    {cash fraction generation next : Int} {restricted reduceOnly : Bool}

/-- Additional direction check in the placement calculation. Other
validity checks on the size, price and portfolio precede this step. -/
def reduces (q delta : Int) : Bool :=
  (q < 0 && delta > 0 && q + delta ≤ 0) || (q > 0 && delta < 0 && q + delta ≥ 0)

theorem exactDirection {q delta : Int} :
    reduces q delta = true ↔ q*delta < 0 ∧ delta.natAbs ≤ q.natAbs := by
  simp only [reduces,Bool.or_eq_true,Bool.and_eq_true,decide_eq_true_eq]
  constructor
  · rintro (⟨⟨hn,hp⟩,_⟩|⟨⟨hp,hn⟩,_⟩)
    · exact ⟨Int.mul_neg_of_neg_of_pos hn hp,by omega⟩
    · exact ⟨Int.mul_neg_of_pos_of_neg hp hn,by omega⟩
  · rintro ⟨neg,fit⟩
    by_cases h : 0 ≤ q
    · have opposite : delta < 0 := by
        by_cases he : 0 ≤ delta
        · have := Int.mul_nonneg h he
          omega
        · omega
      have nz : q ≠ 0 := by intro he;rw [he,Int.zero_mul] at neg;omega
      omega
    · have opposite : 0 < delta := by
        by_cases he : delta ≤ 0
        · have := Int.mul_nonneg_of_nonpos_of_nonpos (show q ≤ 0 by omega) he
          omega
        · omega
      omega

def decideOrder (cash fraction reserved : Int) (pre post : List Row) (x : Row)
    (qty limit fee generation : Int) (restricted reduceOnly : Bool) : Option Int := do
  guard (!reduceOnly || reduces x.leg.q qty)
  reserve cash fraction reserved pre post x qty limit fee generation restricted reduceOnly

theorem decision : decideOrder cash fraction reserved pre post x qty limit fee generation
    restricted reduceOnly = some next ↔
    (reduceOnly = true → x.leg.q*qty < 0 ∧ qty.natAbs ≤ x.leg.q.natAbs) ∧
    reserve cash fraction reserved pre post x qty limit fee generation restricted reduceOnly = some next := by
  cases reduceOnly
  · simp [decideOrder,guard]
  · by_cases ok : reduces x.leg.q qty = true
    · simp [decideOrder,guard,ok,exactDirection.mp ok]
    · simp [decideOrder,guard,ok,mt exactDirection.mpr ok]
      intro eq;contradiction

theorem flatBuy (p : Int) (ok : 0 < p) :
    let x : Row := ⟨1,⟨0,0,0,0,0⟩,p*unit,0,1000,500⟩
    hold [] [] x 1 (100*unit) 1 = (p+9)/10 + max 0 (100-p) + 1 := by
  simp [hold,risk,extra,delta,others,RestingPrice.rounded,claim,requirement,atoms,Rivalt.Cash.scale,unit]
  omega

end Program.RestingBasis
