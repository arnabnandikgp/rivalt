import BankMarkAccepted

namespace Program.BankMarkReaders
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankObservationRuntime BankBoundary
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {m st a b f r d : Raw} {i j n k : Nat}
open BankSlices
open BankMarkFields
open BankMarkAccepted

/-! Acceptance is checked against the current clock. The funding reader
measures publication age at the deadline. The portfolio clock gate also
requires time strictly before that deadline. -/
def live (e : Env) (r : Raw) :=
  RiskWire.live e.clock (read r.data 119 8) (RiskWire.signed r.data 127 8) (deadline r) = true

theorem current (h : Facts e a r) : live e r ↔ e.clock.time < deadline a := by
  rw [live,h.deadline,RiskWire.live_iff]
  exact ⟨fun v => v.2.2.2.2.2,fun v =>
    ⟨h.slot.1,h.slot.2,h.time.1,h.time.2.1,h.time.2.2,v⟩⟩

theorem mark (h : Facts e a r) (copy : boundary b = snapshot e r)
    (timely : e.clock.time ≤ deadline a) :
    FundingWire.validMark b (deadline a) = true ↔ deadline a ≤ RiskWire.signed r.data 127 8 + 600 := by
  have time := h.time
  obtain ⟨price,ts,accepted⟩ := BankMarkFields.stored copy h.size (by omega) h.clock
  simp only [FundingWire.validMark,price,ts,accepted,Bool.and_eq_true,decide_eq_true_eq]
  have bound := h.price
  omega

variable (h : Runtime s p xs len e keys lookup) (count : xs.length = 6)
    (ok : Observe.entry p s = .ok () t)
include h count ok

theorem atDeadline (eq : e.clock.time = deadline (row s p xs 3)) :
    ¬live e (row t p xs 3) ∧
      FundingWire.validMark (row t p xs 4) (deadline (row t p xs 3)) = true := by
  have values := facts h (by unfold BankObservationRoute.Route;omega) ok
  have copy := (BankBoundaryReceipt.timely h count ok (by omega)).1
  refine ⟨fun yes => (Int.lt_irrefl _ (eq ▸ (current values).mp yes)),?_⟩
  rw [values.deadline,mark values copy (by omega),← eq]
  exact values.time.2.2

theorem timely (time : e.clock.time ≤ deadline (row s p xs 3)) :
    FundingWire.validMark (row t p xs 4) (deadline (row t p xs 3)) = true ↔
      deadline (row s p xs 3) ≤ RiskWire.signed (row t p xs 3).data 127 8 + 600 := by
  have values := facts h (by unfold BankObservationRoute.Route;omega) ok
  rw [values.deadline]
  exact mark values (BankBoundaryReceipt.timely h count ok time).1 time

end Program.BankMarkReaders
