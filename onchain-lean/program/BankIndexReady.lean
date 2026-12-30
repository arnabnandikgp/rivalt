import BankIndexEntry

namespace Program.BankIndexReady
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Rivalt.Risk BankTable
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
    {before after : Raw} {leg : Leg} {mid : UInt32} {delta : Int}
open BankIndexRow BankIndexEntry Portfolio BankAuthority

/- Settlement is conditional on funded collection of the debit. The
market-wide index write itself supplies no cash to individual legs. -/
structure Realized (r : Row) (cash : Int) : Prop where
  row : valid r = true
  withinLimits : validLeg (settled r) = true
  backed : 0 ≤ cash - due r
  key : Rivalt.Risk.key (settled r) (cash - due r) = Rivalt.Risk.key r.leg cash
  maintenance : health (settled r) (cash - due r) r.price r.index r.maintenance =
    health r.leg cash r.price r.index r.maintenance
  posted : pending {r with leg := settled r} = (settled r).funding
  clear : due {r with leg := settled r} = 0

theorem realized {r : Row} {cash : Int} (ok : valid r = true) (backed : due r ≤ cash) :
    Realized r cash := by
  obtain ⟨rem,key,normal,posted,clear⟩ := BankIndexSettlement.settleRow r cash backed
  exact ⟨ok,BankIndexLimits.valid r ok,rem,key,normal,posted,clear⟩

variable (h : BankFundRuntime.Finalizer s p xs len e keys)
    (cfg : BankFundRuntime.Configured s p xs len) (n : xs.length ≠ 8)
    (ok : Fund.entry p s = .ok () t)
include h cfg n ok

theorem funded (mid : UInt32) (l : Leg) (cash : Int)
    (input : valid (value (row s p xs 2) mid l) = true)
    (covered : BankIndexRange.Covers l)
    (backed : due (value (row t p xs 2) mid l) ≤ cash) :
    Realized (value (row t p xs 2) mid l) cash := by
  have post := impact h cfg n ok
  exact realized (BankIndexRange.fits post.move input post.index covered) backed

theorem aggregate (mid : UInt32) (groups : List (List Leg))
    (balanced : (groups.map BankIndexTotals.net).sum = 0) :
    (groups.map (BankIndexTotals.pendingFunding (row t p xs 2) mid)).sum =
      (groups.map (BankIndexTotals.pendingFunding (row s p xs 2) mid)).sum ∧
    (groups.map (BankIndexTotals.claims (row t p xs 2))).sum =
      (groups.map (BankIndexTotals.claims (row s p xs 2))).sum :=
  BankIndexTotals.grouped (impact h cfg n ok).move groups mid balanced

end Program.BankIndexReady
