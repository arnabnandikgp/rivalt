import BankReleaseMarkers

namespace Program.BankReleaseFresh
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankWire
open SetupDispatch (advance)
variable {a : ReleaseRoute.Slots} {count n extra : Ptr} {m : Nat}

open BankWithdrawalCursor
open scoped Classical
variable {seen : Ptr} {q : UInt8}

/-- A remaining key can refer back to the seven-account prefix once. -/
def Fresh (xs : List SerializedAccSpec) (i m : Nat) (seen : Ptr) :=
  BankCashUnique.Fresh xs i m seen ∧
  ∀ j, i < j → j ≤ i+m → marker xs j ≠ 255 → marker xs j < 7

theorem weaken (small : q < 7) : q < 9 := UInt8.lt_trans small (by decide)

theorem skip (orig : marker xs (i+1) = 255) :
    Fresh xs i (m+1) seen ↔ Fresh xs (i+1) m seen := by
  unfold Fresh
  rw [BankCashUnique.skip orig]
  apply and_congr_right
  intro _
  constructor
  · exact fun h j lo hi => h j (by omega) (by omega)
  intro h j lo hi ne
  by_cases eq : j = i+1
  · exact (ne (eq.symm ▸ orig)).elim
  exact h j (by omega) (by omega) ne

theorem record (tag : marker xs (i+1) = q) (dup : q ≠ 255) :
    Fresh xs i (m+1) seen ↔ q < 7 ∧ (seen &&& (1 <<< q.toUInt64)) = 0 ∧
      Fresh xs (i+1) m (seen ||| (1 <<< q.toUInt64)) := by
  unfold Fresh
  rw [BankCashUnique.record tag dup]
  constructor
  · rintro ⟨⟨_,clear,tail⟩,low⟩
    have small := low (i+1) (by omega) (by omega) (by rw [tag];exact dup)
    rw [tag] at small
    exact ⟨small,clear,tail,fun j lo hi => low j (by omega) (by omega)⟩
  · rintro ⟨small,clear,tail,low⟩
    refine ⟨⟨weaken small,clear,tail⟩,?_⟩
    intro j lo hi ne
    by_cases eq : j = i+1
    · rw [eq,tag];exact small
    exact low j (by omega) (by omega) ne

end Program.BankReleaseFresh
