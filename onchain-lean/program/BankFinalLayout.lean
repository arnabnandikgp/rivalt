import BankEpochRoute

namespace Program.BankFinalLayout
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTable BankAuthority Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {v w : SvmState} {code : Ptr}
open FundFinalRoute

def Fits (xs : List SerializedAccSpec) (len : Ptr) := xs.length = 5 ∧ 16 ≤ len

variable (h : BankObserved.Input s p xs len) (sel : (message s p xs len).take 8 = tag)
include h sel

theorem route (good : Fits xs len) :
    FundWire.entry p s = execute (slots p xs len) s := by
  have many := Nat.le_of_eq good.1.symm
  rw [BankEpochWire.finalize h sel,ite_eq_left many,ite_eq_left good.2,BankEpochRoute.finalize h.wire many]
  exact ite_eq_left good.1

theorem mismatch (bad : ¬ Fits xs len) :
    ∃ c v, FundWire.entry p s = .err c v ∧ traceOf v = traceOf s := by
  rw [BankEpochWire.finalize h sel]
  by_cases many : 5 ≤ xs.length
  · rw [ite_eq_left many]
    by_cases wide : 16 ≤ len
    · have no : xs.length ≠ 5 := fun eq => bad ⟨eq,wide⟩
      rw [ite_eq_left wide,BankEpochRoute.finalize h.wire many]
      rw [ite_eq_right no]
      exact BankEpochRoute.rejected _ (BankFundTrace.admission _) _ false s
    rw [ite_eq_right wide]
    exact ⟨_,_,rfl,rfl⟩
  rw [ite_eq_right many]
  exact ⟨_,_,rfl,rfl⟩

theorem arguments (wide : 16 ≤ len) :
    let ix := FundingWire.arguments (message s p xs len)
    ix.length = 16 ∧ ix.take 8 = tag ∧ BytesAt s (OwnerPair.message p xs) ix := by
  have w : 16 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
  have full : (message s p xs len).length = len.toNat := BankWire.length ..
  have input := (BankLayout.instruction h.wire h.low).2.1
  have eq : FundingWire.arguments (message s p xs len) = (message s p xs len).take 16 := by
    simp [FundingWire.arguments,sel,tag]
  rw [eq]
  refine ⟨by rw [List.length_take,full,Nat.min_eq_left w],?_,BankWirePair.take input _⟩
  rw [List.take_take,show min 8 16 = 8 by decide]
  exact sel

end Program.BankFinalLayout
