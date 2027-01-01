import PlacementOutputBranch
import BankShape

namespace Program.PlacementOutputEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail rest)
open PlacementChosen (Chosen)
open PlacementPositionRule (address Named)
open PlacementPackedCheck (Allowed step)
open PlacementPositionRoute (page)
open PlacementBranchStart (buffer)
open PlacementContext (base state)
open PlacementContextData (spent Inputs)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementBankOrder (branch)
open PlacementSiteGate (Admissible Prepared)
open PlacementRequestTerms (Valid)
open PlacementRequestRoute (prepare post)
open PlacementOutputDecision (Granted Completed)
variable {s t u v w y z : SvmState} {p len height mask i retained : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip : Raw} {k : Key} {b : UInt8} {rt : StartRule.Runtime}

open PlacementRoute (headers)

def Accept (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  Ready s p xs len height e true ∧ PlacementOutputBranch.Accept s p len xs e

def Refused (s : SvmState) (p height : Ptr) :=
  ∃ code scratch, PlacementEntry.run p height s = .err code scratch ∧
    OwnerReceipt.visible s (PlacementEntry.run p height s) = s

/-- Restrict this theorem to the packed selector, including malformed payloads. -/
structure Context (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (keys : Nat → Key) : Prop where
  tag : (BankWire.message s p xs len).take 8 = PlaceShape.selector true
  h : PlacementRawEntry.Runtime s p xs len e
  clock : PlacementBankClock.Runtime s e
  room : 2720 ≤ s.stackSp.toNat
  service : rt.find = e.derive
  tail : Ready s p xs len height e true → Tail xs keys
  calls : Ready s p xs len height e true → ∀ t, headers p len xs s = .ok () t →
    PlacementContextGate.Services s t p len xs e ∧ PlacementPostingEntry.Services s t p len xs e

variable (c : Context s p len height xs e rt keys)
include c

theorem dispatch :
    PlacementEntry.run p height s = .ok () u ↔
      Ready s p xs len height e true ∧ ∃ t, headers p len xs s = .ok () t ∧
        Read s t e ∧ branch p len xs true (ptr t) (stamp t) = .ok () u := by
  rw [PlacementBankStep.accepted c.h c.clock]
  constructor
  · rintro ⟨b,ready,next⟩
    cases b with
    | false =>
      have eq : PlaceShape.selector true = PlaceShape.selector false := c.tag.symm.trans ready.2.1.1.1
      exact (by decide : PlaceShape.selector true ≠ PlaceShape.selector false) eq |>.elim
    | true =>
      have input := PlacementRawEntry.input c.h ready.1
      obtain ⟨t,ok⟩ := (PlacementBankInput.fixed input).iff.mpr ready.2.1.2.1
      exact ⟨ready,t,ok,next t ok⟩
  · rintro ⟨ready,t,ok,step⟩
    refine ⟨true,ready,?_⟩
    intro v op
    rw [ok] at op
    cases op
    exact step

theorem accepted (ok : PlacementEntry.run p height s = .ok () u) :
    Accept s p len height xs e ∧ ∃ t, headers p len xs s = .ok () t ∧
      Read s t e ∧ PlacementOutputBranch.Receipt s t u p len xs e := by
  obtain ⟨ready,t,op,rd,step⟩ := (dispatch c).mp ok
  obtain ⟨svc,calls⟩ := c.calls ready t op
  have rc := PlacementOutputBranch.receipt c.h ready (c.tail ready) c.room rd svc calls c.service step
  refine ⟨⟨ready,?_⟩,t,op,rd,rc⟩
  obtain ⟨mask,i,ip,retained,_,_,_,_,_,_,checks,_⟩ := rc
  exact ⟨mask,i,ip,retained,checks⟩

theorem decision :
    (∃ u, PlacementEntry.run p height s = .ok () u) ↔ Accept s p len height xs e := by
  constructor
  · rintro ⟨u,ok⟩
    exact (accepted c ok).1
  · rintro ⟨ready,checks⟩
    have input := PlacementRawEntry.input c.h ready.1
    obtain ⟨t,ok⟩ := (PlacementBankInput.fixed input).iff.mpr ready.2.1.2.1
    have rd := PlacementBankClock.read c.clock input.low ((PlacementBankInput.fixed input).frame t ok)
    obtain ⟨svc,calls⟩ := c.calls ready t ok
    obtain ⟨u,step⟩ :=
      (PlacementOutputBranch.decision c.h ready (c.tail ready) c.room rd svc calls c.service).mpr checks
    exact ⟨u,(dispatch c).mpr ⟨ready,t,ok,rd,step⟩⟩

/-- Failed attempts may have written scratch memory and emitted events.
Only the bank state visible after transaction rollback is identified here. -/
theorem rollback : Refused s p height ↔ ¬ Accept s p len height xs e := by
  rw [← decision c]
  constructor
  · rintro ⟨code,t,err,_⟩ ⟨u,ok⟩
    rw [err] at ok
    cases ok
  · exact fun no => BankShape.rollback no

end Program.PlacementOutputEntry
