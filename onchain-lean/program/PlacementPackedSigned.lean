import PlacementAliasComplete
import PlacementSiblingResult

namespace Program.PlacementPackedSigned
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

open PlacementOutputEntry (Refused)
open PlacementAliasSlot (Passive)
open PlacementOutputResult (Output)
open PlacementSiblingResult (Consistent Accounted)

/-- An aliased witness may point at a fixed or a remaining account.
The service agreements for the original-only path are needed only
once the witness list is known to have no duplicate markers. -/
structure Context (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (keys : Nat → Key) : Prop where
  tag : (BankWire.message s p xs len).take 8 = PlaceShape.selector true
  h : PlacementRawEntry.Runtime s p xs len e
  clock : PlacementBankClock.Runtime s e
  room : 2720 ≤ s.stackSp.toNat
  service : rt.find = e.derive
  canonical : Ready s p xs len height e true → BankAlias.Canonical xs keys
  passive : Ready s p xs len height e true → Passive xs
  calls : Ready s p xs len height e true → Tail xs keys →
    ∀ t, headers p len xs s = .ok () t →
    PlacementContextGate.Services s t p len xs e ∧ PlacementPostingEntry.Services s t p len xs e

def Accept (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  BankOriginal.Unique xs ∧ PlacementOutputEntry.Accept s p len height xs e

variable (c : Context s p len height xs e rt keys)
include c

theorem unique (ok : PlacementEntry.run p height s = .ok () u) : BankOriginal.Unique xs := by
  obtain ⟨packed,ready,next⟩ := (PlacementBankStep.accepted c.h c.clock).mp ok
  cases packed with
  | false =>
    have eq : PlaceShape.selector true = PlaceShape.selector false := c.tag.symm.trans ready.2.1.1.1
    exact (by decide : PlaceShape.selector true ≠ PlaceShape.selector false) eq |>.elim
  | true =>
    have input := PlacementRawEntry.input c.h ready.1
    obtain ⟨t,op⟩ := (PlacementBankInput.fixed input).iff.mpr ready.2.1.2.1
    obtain ⟨rd,step⟩ := next t op
    exact PlacementAliasComplete.unique c.h ready c.room rt (c.passive ready) rd step

theorem original (all : BankOriginal.Unique xs) :
    PlacementOutputEntry.Context s p len height xs e rt keys := by
  have tail (ready : Ready s p xs len height e true) : Tail xs keys :=
    ⟨c.canonical ready,fun j _ lt => all j lt,
      fun j lo lt => c.passive ready j lo lt (all j lt)⟩
  exact ⟨c.tag,c.h,c.clock,c.room,c.service,tail,fun ready => c.calls ready (tail ready)⟩

theorem decision :
    (∃ w, PlacementEntry.run p height s = .ok () w) ↔ Accept s p len height xs e := by
  constructor
  · rintro ⟨w,op⟩
    have all := unique c op
    exact ⟨all,(PlacementOutputEntry.accepted (original c all) op).1⟩
  · rintro ⟨all,yes⟩
    exact (PlacementOutputEntry.decision (original c all)).mpr yes

theorem complete (ok : PlacementEntry.run p height s = .ok () w) :
    Accept s p len height xs e ∧ BankAlias.Distinct keys xs.length ∧
    ∃ ip mask i retained cost total, Output s w p len xs e ip mask i retained cost total ∧
      ∀ extra, Consistent (rows s p xs).order ip extra → Accounted s w p len xs i retained ip extra := by
  have yes := (decision c).mp ⟨w,ok⟩
  exact ⟨yes,(BankAlias.distinct (c.canonical yes.2.1)).mp yes.1,
    PlacementSiblingResult.committed (original c yes.1) ok⟩

theorem refused : Refused s p height ↔ ¬ Accept s p len height xs e := by
  rw [← decision c]
  constructor
  · rintro ⟨code,t,err,_⟩ ⟨u,ok⟩
    rw [err] at ok
    cases ok
  · exact fun no => BankShape.rollback no

theorem duplicate (alias : ¬ BankOriginal.Unique xs) : Refused s p height :=
  (refused c).mpr fun yes => alias yes.1

end Program.PlacementPackedSigned
