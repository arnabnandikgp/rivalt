import BankBoundaryWrite

namespace Program.BankBoundaryReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable ObserveProject
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key} {a b r f : Raw}
open BankBoundary
open BankAuthority
open BankObservationRuntime BankObservationComplete

theorem committed (h : Runtime s p xs len e keys lookup) (count : xs.length = 6)
    (ok : Observe.entry p s = .ok () t) :
    Stored e (row s p xs 3) (row t p xs 3) (row s p xs 4) (row t p xs 4) := by
  have route : BankObservationRoute.Route xs := ⟨by omega,by omega⟩
  obtain ⟨⟨rfl,sel,_,rule⟩,_,update,_,_,retained⟩ := accepted h route ok
  have b := BankObservationRequired.required h.serialized (by have := h.room;omega) sel ok
  obtain ⟨pre,_⟩ := rule
  simp only [count,show ¬ (6:Nat) = 5 by decide,ite_false] at pre
  have good := pre.2.1
  simp only [Observation.funding,Bool.and_eq_true,decide_eq_true_eq,and_assoc] at good
  rw [retained count]
  exact BankBoundaryWrite.stored e (BankTable.size.trans (b.funding count).width)
    (BankTable.size.trans b.records.risk.width) good.2.2.2 update.other

theorem late (h : Runtime s p xs len e keys lookup) (count : xs.length = 6)
    (ok : Observe.entry p s = .ok () t) (after : deadline (row s p xs 3) < e.clock.time) :
    boundary (row t p xs 4) = boundary (row s p xs 4) ∧
      field (row t p xs 4) (offset (row t p xs 4)+72) 16 = stamp e := by
  have result := committed h count ok
  exact ⟨result.retained.trans (ite_eq_right (Int.not_le.mpr after)),result.latest⟩

theorem timely (h : Runtime s p xs len e keys lookup) (count : xs.length = 6)
    (ok : Observe.entry p s = .ok () t) (before : e.clock.time ≤ deadline (row s p xs 3)) :
    boundary (row t p xs 4) = snapshot e (row t p xs 3) ∧
      field (row t p xs 4) (offset (row t p xs 4)+72) 16 = stamp e := by
  have result := committed h count ok
  exact ⟨result.retained.trans (ite_eq_left before),result.latest⟩

end Program.BankBoundaryReceipt
