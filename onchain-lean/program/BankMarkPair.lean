import BankMarkReaders

namespace Program.BankMarkPair
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankObservationRuntime BankBoundary
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {m st a b f r d : Raw} {i j n k : Nat}
open BankSlices
open BankMarkFields
open BankMarkAccepted

/-! After a timely refresh and then a late one, closing the original
period uses the timely price and measures its age at the deadline. -/
def eligible (a r : Raw) :=
  deadline a ≤ RiskWire.signed r.data 127 8 + 600

def closingPrice (b : Raw) := FundingWire.int b (FundingWire.offset b) 16

structure Closing (r a b : Raw) : Prop where
  price : closingPrice b = RiskWire.signed r.data 135 16
  bounded : 0 < closingPrice b ∧ closingPrice b ≤ 10^15
  age : FundingWire.validMark b (deadline a) = true ↔ eligible a r

theorem «closing» (h : Runtime s p xs len e keys lookup) (n : xs.length = 6)
    (first : Observe.entry p s = .ok () t) (timely : e.clock.time ≤ deadline (row s p xs 3))
    (next : BankBoundaryPair.Handoff t u p q xs ys)
    (g : Runtime u q ys size e' keys' lookup') (m : ys.length = 6)
    (second : Observe.entry q u = .ok () v) (late : deadline (row s p xs 3) < e'.clock.time) :
    Closing (row t p xs 3) (row v q ys 3) (row v q ys 4) := by
  obtain ⟨_,copy,_,stop,_⟩ := BankBoundaryPair.pair h n first timely next g m second late
  have values := facts h (by unfold BankObservationRoute.Route;omega) first
  have age := BankMarkReaders.mark values copy timely
  have time := values.time
  have quote := (BankMarkFields.stored copy values.size (by omega) values.clock).1
  refine ⟨quote,?_,?_⟩
  · rw [closingPrice,quote]
    exact values.price
  · rw [eligible,stop]
    exact age

end Program.BankMarkPair
