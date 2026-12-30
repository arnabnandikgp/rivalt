import BankIndexRange

namespace Program.BankIndexSettlement
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Rivalt.Risk BankTable
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
    {before after : Raw} {leg : Leg} {mid : UInt32} {delta : Int}
open Portfolio

/- Actual cash must cover the debit when it is paid. Cash and debit
are expressed in index ticks here. -/
theorem settleRow (r : Row) (cash : Int) (backed : due r ≤ cash) :
    0 ≤ cash - due r ∧
    Rivalt.Risk.key (settled r) (cash - due r) = Rivalt.Risk.key r.leg cash ∧
    health (settled r) (cash - due r) r.price r.index r.maintenance =
      health r.leg cash r.price r.index r.maintenance ∧
    pending {r with leg := settled r} = (settled r).funding ∧
    due {r with leg := settled r} = 0 := by
  obtain ⟨q,basis,checkpoint,trading,funding,_,eq⟩ := settlement r
  have again : pending {r with leg := settled r} = (settled r).funding := by
    change (settled r).funding + (settled r).checkpoint - (settled r).q * r.index = _
    rw [checkpoint,Int.add_sub_cancel]
  refine ⟨by omega,?_,?_,again,?_⟩
  · unfold Rivalt.Risk.key
    unfold claim at eq
    rw [q,basis] at eq
    rw [basis]
    omega
  · rw [health,health,q,eq]
    congr 2
    omega
  · unfold due
    rw [again]
    dsimp
    omega

theorem terms (r : Row) :
    (settled r).trading ≤ max 0 r.leg.trading ∧
    (settled r).funding ≤ max 0 (pending r) := by
  simp only [settled]
  omega

end Program.BankIndexSettlement
