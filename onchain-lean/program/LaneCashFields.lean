import LaneCashDirection
import TickAfter

namespace Program.LaneCashFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashOutcome (position)
open LaneCashProvisional (Shape slot ps fixed)
open LaneCashHealth (funded)
open Governance (Env)
open LaneCashClaimBody (values)
open LaneCashClaimTerms (Terms)
open LaneCashPrior (orders origin)
open LaneEndField (same len)
open TickMemberFunds (allowed)
open TickMemberWeight (small)
variable {l b : Ptr} {a : Accounts} {rows : List Raw} {req : Request} {e : Env} {plan : Plan}
    {w f c q : Ptr}

theorem retained (h : Shape a) (plan : Plan) (i k : Nat) (away : i+k ≤ 81 ∨ 129 ≤ i) :
    read (position a plan).data i k = read (slot a plan).data i k := by
  have size : (values plan).length = 48 := by simp [values,Cross.enc,width]
  rw [← LaneCashProvisional.copied h]
  exact disjointPut _ _ _ _ _ (by rw [ps h,size];decide) (by rw [size];exact away)

theorem fixedPart (h : Shape a) (plan : Plan) (i k : Nat) (lo : 53 ≤ i)
    (hi : i+k ≤ 149) (away : i+k ≤ 81 ∨ 129 ≤ i) :
    read (position a plan).data i k = read a.position.data i k :=
  (retained h plan i k away).trans (fixed h plan i k lo hi)

theorem funds (h : Terms a plan) :
    read (position a plan).data 45 8 = plan.after.cash ∧
    read (position a plan).data 149 8 = plan.after.fraction := by
  have sh := h.shape
  have fit : 45+8 ≤ a.position.data.length := by rw [sh.position];decide
  rw [retained sh _ 45 8 (by decide),retained sh _ 149 8 (by decide),slot,
    same (by rw [len fit,sh.position];decide) (.inl (by decide)),
    LaneEndField.store fit h.cash,
    LaneEndField.store (by rw [len fit,sh.position];decide) h.fraction]
  exact ⟨rfl,rfl⟩

theorem eligible (cash : c.toNat = plan.after.cash) (frac : f.toNat = plan.after.fraction)
    (ok : LaneCashPlan.plan e a rows req = some plan) : allowed c f := by
  have h := (LaneCashEffects.invariant ok).2.2.2.2.2.1
  simp only [funded,Bool.and_eq_true,decide_eq_true_eq] at h
  rw [allowed,TickMemberFunds.funds,cash,frac]
  exact h

theorem priorBound {l : Rivalt.Risk.Leg} (ok : Portfolio.validLeg l) :
    small l ∧ l.q.natAbs ≤ 100000000 := by
  simp only [Portfolio.validLeg,Portfolio.within,Portfolio.coefficientLimit,List.all_cons,
    List.all_nil,Bool.and_eq_true,decide_eq_true_eq] at ok
  unfold small
  omega

theorem bounds (prior : LaneCashPrior.valid e a rows)
    (ok : LaneCashPlan.plan e a rows req = some plan) :
    small plan.position ∧ plan.position.q.natAbs ≤ 100000000 := by
  have before := priorBound (LaneCashPrior.funded prior).1
  refine ⟨?_,by rw [(LaneCashEffects.invariant ok).1];exact before.2⟩
  rcases LaneCashSelection.decision.mp ok with ⟨_,_,_,rfl⟩|⟨_,x,_,_,_,_,rel,_,rfl⟩
  · exact before.1
  · exact (TickMemberWeight.bounds (LaneCashMove.outgoing.mp rel).2.2.2.1).2

theorem activeWidth (prior : LaneCashPrior.valid e a rows)
    (ok : LaneCashPlan.plan e a rows req = some plan) (wd : w.toNat = LaneCashPrior.width a)
    (off : orders a = false) (live : plan.position.q ≠ 0) :
    TickMemberLive.Live plan.position w := by
  have q : (origin a).q ≠ 0 := by
    rw [← (LaneCashEffects.invariant ok).2.2.1];exact live
  obtain ⟨lo,hi,_⟩ := LaneCashPrior.live prior off q
  have b := bounds prior ok
  exact ⟨⟨by omega,b.2⟩,by rw [wd];exact ⟨lo,hi⟩,b.1⟩

end Program.LaneCashFields
