import BankMarkSettlement
import FundFinalEntry

namespace Program.BankMarkFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankObservationRuntime BankBoundary
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {m st a b f r d : Raw} {i j n k : Nat}
open BankSlices
open BankMarkFields
open BankMarkAccepted
open BankMarkPair
open BankMarkSettlement FundFinalAdmission
variable {y : Rows} {ix : Bytes} {slots : Slots} {out : FundingWire.Final}

/-! The finalizer uses the price from the timely snapshot to decide the
current increment. Its output may carry a different price for next time. -/
def Contract (e : Env) (r : Raw) (y : Rows) (ix : Bytes) (out : FundingWire.Final) :=
  Allowed e y ∧ FundContext.Ready y.a y.f y.x ∧
    ((FundingWire.config y.f).seconds : Int) ≤ deadline y.a ∧ deadline y.a ≤ e.clock.time ∧
    ∃ z decision seq, FundFinalPlan.Integrated y.a y.f y.x z ∧
      terms r y.a y.f (read ix 8 8) e.clock.time.toNat z.1 z.2 = some decision ∧
      FundFinalHost.Fields y.a y.f decision ∧ Transfer.next (word y.a 230) = some seq ∧
      FundFinalHost.output e.clock y.m y.a y.f y.x z decision seq = out

variable (h : FundFinalInput.Linked s p xs slots e y ix) (copy : Closing r y.a y.f)
include h copy

theorem host : FundFinalWire.Host e ix y out ↔ Contract e r y ix out := by
  rw [FundFinalWire.host h.head h.len e y h.cfg]
  unfold FundFinalWire.Valid FundFinalWire.output
  rw [← FundFinish.host h.cfg,FundFinalHost.steps]
  simp only [Contract,and_assoc,← priority copy]
  rfl

theorem committed (ok : Fund.entry p s = .ok () t) :
    ∃ out, Contract e r y ix out ∧ FundFinalInput.Effect s t slots out := by
  obtain ⟨actual,yes,effect⟩ := FundFinalEntry.committed h ok
  exact ⟨actual,(host h copy).mp yes,effect⟩

theorem decision : (∃ t, Fund.entry p s = .ok () t) ↔ ∃ out, Contract e r y ix out := by
  rw [FundFinalEntry.accepted h]
  exact exists_congr (fun _ => host h copy)

theorem refused (no : ¬∃ out, Contract e r y ix out) :
    ∃ code scratch, Fund.entry p s = .err code scratch ∧ OwnerReceipt.visible s (Fund.entry p s) = s :=
  BankShape.rollback (fun ok => no ((decision h copy).mp ok))

end Program.BankMarkFinish
