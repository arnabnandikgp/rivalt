import BankBoundaryReceipt

namespace Program.BankBoundaryPair
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable ObserveProject
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key} {a b r f : Raw}
open BankBoundary
open BankObservationRuntime BankObservationComplete
open BankAuthority

/-! Two successful refreshes on opposite sides of the deadline. Only
the prior funding and risk data cross the call boundary. The accounts
can have different addresses in memory and different privileges. -/
structure Handoff (t u : SvmState) (p q : Ptr) (xs ys : List SerializedAccSpec) : Prop where
  risk : (row u q ys 3).data = (row t p xs 3).data
  fund : (row u q ys 4).data = (row t p xs 4).data

theorem pair (h : Runtime s p xs len e keys lookup) (n : xs.length = 6)
    (first : Observe.entry p s = .ok () t) (timely : e.clock.time ≤ deadline (row s p xs 3))
    (next : Handoff t u p q xs ys)
    (g : Runtime u q ys size e' keys' lookup') (m : ys.length = 6)
    (second : Observe.entry q u = .ok () v) (late : deadline (row s p xs 3) < e'.clock.time) :
    offset (row v q ys 4) = offset (row s p xs 4) ∧
    boundary (row v q ys 4) = snapshot e (row t p xs 3) ∧
    field (row v q ys 4) (offset (row v q ys 4)+72) 16 = stamp e' ∧
    deadline (row v q ys 3) = deadline (row s p xs 3) ∧
    (word (row v q ys 3) 230).toNat = (word (row s p xs 3) 230).toNat + 2 := by
  have left := BankBoundaryReceipt.committed h n first
  have right := BankBoundaryReceipt.committed g m second
  have time : deadline (row u q ys 3) = deadline (row s p xs 3) := by
    rw [← left.unchanged,deadline,deadline,next.risk]
  have bounded := (BankBoundaryReceipt.timely h n first timely).1
  have later := (BankBoundaryReceipt.late g m second (time.symm ▸ late)).1
  have a := (accepted h (by unfold BankObservationRoute.Route;omega) first).2.2.1.sequence
  have b := (accepted g (by unfold BankObservationRoute.Route;omega) second).2.2.1.sequence
  refine ⟨right.position.trans ?_,later.trans ?_,right.latest,right.unchanged.trans time,?_⟩
  · rw [← left.position,offset,offset,next.fund]
  · rw [← bounded,boundary,boundary,field,field,offset,offset,next.fund]
  · rw [b,show word (row u q ys 3) 230 = word (row t p xs 3) 230 by rw [word,word,next.risk],a]

end Program.BankBoundaryPair
