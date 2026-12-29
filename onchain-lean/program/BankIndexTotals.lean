import BankIndexLeg

namespace Program.BankIndexTotals
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Rivalt.Risk BankTable
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
    {before after : Raw} {leg : Leg} {mid : UInt32} {delta : Int}
open BankIndexRow BankIndexLeg

def net (book : List Leg) := (book.map Leg.q).sum

def pendingFunding (r : Raw) (mid : UInt32) (book : List Leg) :=
  (book.map fun l => Portfolio.pending (value r mid l)).sum

def claims (r : Raw) (book : List Leg) := (book.map (marked r)).sum

theorem sumShift {new old : Leg → Int} (eq : ∀ l, new l = old l - l.q * delta)
    (book : List Leg) :
    (book.map new).sum = (book.map old).sum - net book * delta := by
  unfold net
  induction book with
  | nil => simp
  | cons l ls ih =>
    simp only [List.map_cons,List.sum_cons,eq l,ih,Int.add_mul]
    omega

variable (h : Move before after delta)
include h

/- An arbitrary subset can have a nonzero net. Account for it before
using neutrality of the complete market. -/
theorem changes (book : List Leg) (mid : UInt32) :
    pendingFunding after mid book = pendingFunding before mid book - net book * delta ∧
    claims after book = claims before book - net book * delta :=
  ⟨sumShift (funding h mid) book,sumShift (change h) book⟩

theorem conserved (book : List Leg) (mid : UInt32) (balanced : net book = 0) :
    pendingFunding after mid book = pendingFunding before mid book ∧ claims after book = claims before book := by
  simpa only [balanced,Int.zero_mul,Int.sub_zero] using changes h book mid

theorem grouped (groups : List (List Leg)) (mid : UInt32)
    (balanced : (groups.map net).sum = 0) :
    (groups.map (pendingFunding after mid)).sum = (groups.map (pendingFunding before mid)).sum ∧
    (groups.map (claims after)).sum = (groups.map (claims before)).sum := by
  have totals :
      (groups.map (pendingFunding after mid)).sum =
        (groups.map (pendingFunding before mid)).sum - (groups.map net).sum * delta ∧
      (groups.map (claims after)).sum =
        (groups.map (claims before)).sum - (groups.map net).sum * delta := by
    clear balanced
    induction groups with
    | nil => simp
    | cons g gs ih =>
      simp only [List.map_cons,List.sum_cons,(changes h g mid).1,(changes h g mid).2,
        ih.1,ih.2,Int.add_mul]
      constructor <;> omega
  simpa only [balanced,Int.zero_mul,Int.sub_zero] using totals

end Program.BankIndexTotals
