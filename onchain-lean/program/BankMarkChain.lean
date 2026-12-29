import BankMarkFinish

namespace Program.BankMarkChain
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankObservationRuntime BankBoundary
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {m st a b f r d : Raw}
open BankSlices
open BankMarkFields
open BankMarkAccepted
open BankMarkPair
open BankMarkSettlement FundFinalAdmission
variable {y : Rows} {ix : Bytes} {slots : Slots} {out : FundingWire.Final}

/-! Three invocations. Rebind the funding and risk data at each handoff
without presuming that the price, freshness test or increment survived. -/
variable {z final : SvmState} {addr : Ptr} {accounts : List SerializedAccSpec} {env : Env}
    (h : Runtime s p xs len e keys lookup) (n : xs.length = 6)
    (first : Observe.entry p s = .ok () t) (timely : e.clock.time ≤ deadline (row s p xs 3))
    (next : BankBoundaryPair.Handoff t u p q xs ys)
    (g : Runtime u q ys size e' keys' lookup') (count : ys.length = 6)
    (second : Observe.entry q u = .ok () v) (late : deadline (row s p xs 3) < e'.clock.time)
    (risk : y.a.data = (row v q ys 3).data) (fund : y.f.data = (row v q ys 4).data)
    (link : FundFinalInput.Linked z addr accounts slots env y ix)

theorem readMark (eq : b.data = f.data) :
    FundingWire.validMark b = FundingWire.validMark f := by
  cases b
  cases f
  simp only at eq
  subst_vars
  rfl

include h n first timely next g count second late risk fund

theorem carried : Closing (row t p xs 3) y.a y.f := by
  have proof := BankMarkPair.closing h n first timely next g count second late
  constructor
  · simpa only [closingPrice,FundingWire.offset,FundingWire.int,fund] using proof.price
  · simpa only [closingPrice,FundingWire.offset,FundingWire.int,fund] using proof.bounded
  · have retime : deadline y.a = deadline (row v q ys 3) := by rw [deadline,deadline,risk]
    have mark : FundingWire.validMark y.f = FundingWire.validMark (row v q ys 4) :=
      readMark fund
    rw [mark,eligible,retime]
    exact proof.age

include link

theorem decision : (∃ final, Fund.entry addr z = .ok () final) ↔
    ∃ out, BankMarkFinish.Contract env (row t p xs 3) y ix out :=
  BankMarkFinish.decision link (carried h n first timely next g count second late risk fund)

theorem committed (step : Fund.entry addr z = .ok () final) :
    ∃ out, BankMarkFinish.Contract env (row t p xs 3) y ix out ∧ FundFinalInput.Effect z final slots out :=
  BankMarkFinish.committed link (carried h n first timely next g count second late risk fund) step

theorem refused (no : ¬∃ out, BankMarkFinish.Contract env (row t p xs 3) y ix out) :
    ∃ code scratch, Fund.entry addr z = .err code scratch ∧ OwnerReceipt.visible z (Fund.entry addr z) = z :=
  BankMarkFinish.refused link (carried h n first timely next g count second late risk fund) no

end Program.BankMarkChain
