import BankIndexLimits

namespace Program.BankIndexEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Rivalt.Risk BankTable
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
    {before after : Raw} {leg : Leg} {mid : UInt32} {delta : Int}
open BankIndexRow BankIndexLeg BankIndexTotals Portfolio BankWire BankAuthority

def applied (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Int :=
  let risk := row s p xs 2
  let fund := row s p xs 3
  (FundFinalPlan.delta risk fund (FundEpoch.total risk fund (row s p xs 4))).ticks

structure Impact (before after : Raw) (delta : Int) : Prop where
  move : Move before after delta
  index : (int after 181 16).natAbs ≤ 10^21
  step : delta.natAbs ≤ 10^21
  sequence : (word after 230).toNat = (word before 230).toNat+1
  policy : read after.data 213 17 = read before.data 213 17
  holds : after.data.drop 238 = before.data.drop 238

variable (h : BankFundRuntime.Finalizer s p xs len e keys)
    (cfg : BankFundRuntime.Configured s p xs len) (n : xs.length ≠ 8)
    (ok : Fund.entry p s = .ok () t)
include h cfg n ok

theorem impact : Impact (row s p xs 2) (row t p xs 2) (applied s p xs) := by
  obtain ⟨_,prog,_⟩ := BankFinalDecision.accepted h cfg n ok
  have post := BankCloseValue.settled h cfg n ok
  exact ⟨move prog.price post.applied,post.limit,post.delta,prog.counter,prog.policy,prog.holds⟩

theorem neutral (mid : UInt32) (book : List Leg) (balanced : net book = 0) :
    pendingFunding (row t p xs 2) mid book = pendingFunding (row s p xs 2) mid book ∧
    BankIndexTotals.claims (row t p xs 2) book = BankIndexTotals.claims (row s p xs 2) book :=
  conserved (impact h cfg n ok).move _ _ balanced

theorem account (mid : UInt32) (l : Leg) (cash : Int) :
    let r := value (row s p xs 2) mid l
    let u := value (row t p xs 2) mid l
    pending u = pending r - l.q * applied s p xs ∧
    (normal (row t p xs 2) l cash ≤ 0 ↔
      l.q * (point (row s p xs 2) l - 10000 * applied s p xs) ≤ Rivalt.Risk.key l cash * 10000) ∧
    (valid r = true → (valid u = true ↔
      within (pending r - l.q * applied s p xs) coefficientLimit = true)) := by
  have post := impact h cfg n ok
  exact ⟨funding post.move mid l,exactBreach post.move l cash,
    fun input => BankIndexRoom.exactRoom post.move input post.index⟩

end Program.BankIndexEntry
