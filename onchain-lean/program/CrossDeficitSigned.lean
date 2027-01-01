import CrossDeficitBank

namespace Program.CrossDeficitSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitWire (slots)
open CrossDeficitAdmission (audit)
open CrossDeficitValidate (suffix)
open CrossDeficitBegin (Initial)
open CrossDeficitPlan (Track attempt output rewrite)
open CrossDeficitDecision (approved trace)
open CrossDeficitWritten (Written)
open CrossDeficitAttest (Matches)
open BankWire (message)
open GovernInput (Frame)
open GovernProof (Success)
variable {s t : SvmState} {p len : Ptr} {ds : List SerializedAccSpec} {a : Track}
    {all out : List Row} {events : List Bytes}

open CrossDeficitBank (Bank full short matched)
variable (h : Bank s p len ds rt all)
include h

theorem applied (op : CrossDeficit.entry p s = .ok () t) :
    let q := slots p ds len
    let msg := message s p ds len
    ∃ b rest xs a, all = rows b rest ∧ approved rt s.slot msg b rest xs a ∧
      attempt rt s.slot msg all = (some (rows (output b a) (rest.map (rewrite a))),trace b xs a) ∧
      Written s t p ds (dataPtr q.margin) q.session b rest xs a := by
  by_cases enough : 3 ≤ all.length
  · obtain ⟨b,rest,rfl⟩ := full enough
    have run := matched h
    rw [op] at run
    obtain ⟨xs,a,valid,expected,writes⟩ := run
    exact ⟨b,rest,xs,a,rfl,valid,expected,writes⟩
  · obtain ⟨code,err⟩ := (short h enough).2
    rw [op] at err
    cases err

theorem denied {code : UInt64} (op : CrossDeficit.entry p s = .err code t) :
    let plan := attempt rt s.slot (message s p ds len) all
    plan.1 = none ∧ traceOf t = traceOf (OwnerTriple.logged s plan.2) ∧
      OwnerReceipt.visible s (CrossDeficit.entry p s) = s := by
  rw [op]
  by_cases enough : 3 ≤ all.length
  · obtain ⟨b,rest,rfl⟩ := full enough
    have run := matched h
    rw [op] at run
    obtain ⟨bad,events⟩ := run
    exact ⟨bad,events,rfl⟩
  · obtain ⟨plan,_,err⟩ := short h enough
    rw [op] at err
    cases err
    rw [plan]
    exact ⟨rfl,by rw [OwnerTriple.noneLogged],rfl⟩

theorem complete : Success (CrossDeficit.entry p s) ↔
    ∃ out events, attempt rt s.slot (message s p ds len) all = (some out,events) := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨_,_,_,_,_,_,yes,_⟩ := applied h op
    exact ⟨_,_,yes⟩
  · rintro ⟨out,events,yes⟩
    cases op : CrossDeficit.entry p s with
    | ok _ t => exact ⟨t,rfl⟩
    | err code t =>
      have bad := (denied h op).1
      rw [yes] at bad
      cases bad

/-- Refusal leaves no visible writes, including when a market gate or the
final signal has already been emitted. The attempted event prefix is exact. -/
theorem refused :
    let plan := attempt rt s.slot (message s p ds len) all
    plan.1 = none ↔ ∃ code st, CrossDeficit.entry p s = .err code st ∧
      OwnerReceipt.visible s (CrossDeficit.entry p s) = s ∧
      traceOf st = traceOf (OwnerTriple.logged s plan.2) := by
  constructor
  · intro fail
    cases op : CrossDeficit.entry p s with
    | ok _ t =>
      obtain ⟨out,logs,yes⟩ := (complete h).mp ⟨t,op⟩
      rw [yes] at fail
      cases fail
    | err code st => exact ⟨code,st,rfl,rfl,(denied h op).2.1⟩
  · rintro ⟨code,st,op,_,_⟩
    exact (denied h op).1

end Program.CrossDeficitSigned
