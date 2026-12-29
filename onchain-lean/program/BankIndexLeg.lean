import BankIndexRow

namespace Program.BankIndexLeg
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Rivalt.Risk BankTable
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
    {before after : Raw} {leg : Leg} {mid : UInt32} {delta : Int}
open BankIndexRow

def marked (r : Raw) (l : Leg) :=
  claim l (int r 135 16 * Portfolio.quantum) (int r 181 16)

def normal (r : Raw) (l : Leg) (cash : Int) :=
  health l cash (int r 135 16 * Portfolio.quantum) (int r 181 16) (read r.data 179 2)

def point (r : Raw) (l : Leg) :=
  coordinate (side l.q) (int r 135 16 * Portfolio.quantum) (int r 181 16) (read r.data 179 2)

variable (h : Move before after delta)
include h

/- No position rewrite occurs. Both the funding component and the whole
mark-to-market claim move by the same signed amount, even for a flat claim. -/
theorem funding (mid : UInt32) (l : Leg) :
    Portfolio.pending (value after mid l) =
      Portfolio.pending (value before mid l) - l.q * delta := by
  simp only [Portfolio.pending,value,h.index,Int.mul_add]
  omega

theorem change (l : Leg) :
    marked after l = marked before l - l.q * delta := by
  simp only [marked,claim,h.price,h.index,Int.mul_add]
  omega

theorem healthShift (l : Leg) (cash : Int) :
    normal after l cash = normal before l cash - l.q * delta * 10000 := by
  simp only [normal,health,claim,h.price,h.maintenance,h.index,Int.mul_add]
  omega

theorem coordinateShift (l : Leg) :
    point after l = point before l - 10000 * delta := by
  simp only [point,coordinate,h.price,h.maintenance,h.index,Int.mul_add]
  omega

theorem exactBreach (l : Leg) (cash : Int) :
    normal after l cash ≤ 0 ↔
      l.q * (point before l - 10000 * delta) ≤ Rivalt.Risk.key l cash * 10000 := by
  rw [← coordinateShift h l]
  exact Rivalt.Risk.breach ..

end Program.BankIndexLeg
