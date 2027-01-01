import ProducerRegistrationEffect
import CreateGrantStore

namespace Program.ProducerFill
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CreateMarginStore (Filled)
open StoreImage (Updated)

/-- Unwritten gaps in a fresh allocation stay zero. -/
theorem skip {s t : SvmState} {p : Ptr} {n : Nat} {pre : Bytes}
    (h : Filled s t p (Creation.zeros n) pre) (k : Nat) (fit : pre.length + k ≤ n) :
    Filled s t p (Creation.zeros n) (pre ++ Creation.zeros k) := by
  obtain ⟨_,u⟩ := h
  unfold Filled Creation.zeros at *
  rw [List.length_append,List.length_replicate,List.length_replicate]
  refine ⟨fit,?_⟩
  have split := List.take_append_drop k (List.drop pre.length (List.replicate n (0 : UInt8)))
  rw [List.drop_drop,List.drop_replicate,List.take_replicate,
    Nat.min_eq_left (by omega : k ≤ n - pre.length),List.drop_replicate] at split
  rw [List.append_assoc,List.drop_replicate,split]
  rw [List.drop_replicate] at u
  exact u

theorem finish {s t : SvmState} {p : Ptr} {xs pre : Bytes}
    (h : Filled s t p xs pre) (size : pre.length = xs.length) : Updated s t p pre := by
  have u := h.2
  rw [List.drop_eq_nil_of_le (Nat.le_of_eq size.symm),List.append_nil] at u
  exact u

end Program.ProducerFill
