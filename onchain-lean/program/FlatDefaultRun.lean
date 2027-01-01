import FlatDefaultEvent
import FlatDefaultRights

namespace Program.FlatDefaultRun
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultSpace (Space)
open FlatDefaultData (Data Width)
open FlatDefaultBudget (charges residues nfit rfit)
open FlatDefaultReserve (atom returned)
open FlatDefaultToken (Transfer Called Drawn Returned Service)
open FlatDefaultFrame (Stable stable refundInput)
open FlatDefaultPackets (returnPayment)
open FlatDefaultSeedsTable (payout)
open SweepFeesMath (plus minus)
open LaneEndSigns (wordNat)
open SweepFeesEligible (load)
open FundSpec (Spec)

open FlatDefaultMove (Paid)
open FlatDefaultDebt (low high)
open FlatDefaultReserve (difference)
open WideValue (join)
open WideMemory (value)
open SweepFeesEligible (requireStep)
open FlatDefaultLimits (sequence)

open FlatDefaultRows (Rows changed)
open FlatDefaultReserve (finish)
open FlatDefaultOffer (move)
open FlatDefaultPost (post)
open FlatDefaultEvent (emit)
open FlatDefaultRights (Conserved conserved)
open GovernInput (Frame)
open GovernEmit (Emits)
variable {z : SvmState}

structure Effect (s z : SvmState) (q : Slots) (b : Bundle) : Prop where
  steps : ∃ t u, Paid s t q b ∧ Rows s t u q b changed ∧ Emits u z (event b)
  conserved : Conserved b (result b)

theorem split :
    finish q b s = .ok () z ↔ ∃ t u v,
      move q (atom b) (returned b) s = .ok () t ∧
      FlatDefaultTests.tests q b t = .ok () u ∧
      post q b u = .ok () v ∧ emit q b v = .ok () z := by
  simp only [finish,FlatDefaultOffer.close,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨t,a,u,c,v,d,e⟩
    exact ⟨t,u,v,a,c,d,e⟩
  · rintro ⟨t,u,v,a,c,d,e⟩
    exact ⟨t,a,u,c,v,d,e⟩

theorem issue (im : Data s q msg b) (w : Width b) (sp : Space q b) (depth : 1152 ≤ s.stackSp.toNat)
    (acc : accounting b) (valid : valid b) (h : Paid s t q b) (ok : room b) (fit : counters b) :
    ∃ v z, post q b t = .ok () v ∧ emit q b v = .ok () z ∧ Effect s z q b := by
  obtain ⟨v,run,rows⟩ := FlatDefaultPost.updated im w sp h acc valid ok fit
  have level := h.level
  have size : 296 ≤ v.stackSp.toNat := by
    rw [rows.level]
    split at level <;> omega
  have money := conserved w acc ok fit
  have src := FlatDefaultEventInput.ready im w sp rows money.money money.journal
  have enc := FlatDefaultDebt.exactDebt (FlatDefaultDebt.encodedDebt im.ip.bytes w.ip) valid acc.1
  obtain ⟨z,ev,out⟩ := FlatDefaultEvent.logged src w acc enc size
  exact ⟨v,z,run,ev,⟨t,v,h,rows,out⟩,money⟩

theorem receipt (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (depth : 1152 ≤ s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (acc : accounting b) (valid : valid b) (service : Service s q b) :
    Spec s (finish q b) (token b ∧ room b ∧ counters b) (fun z => Effect s z q b) := by
  have run := FlatDefaultMove.checked im w sp (by omega) hi acc service
  constructor
  · rintro ⟨tok,ok,fit⟩
    obtain ⟨t,op⟩ := run.complete tok
    have h := (run.committed op).2
    have checked := (FlatDefaultTests.checked im w sp h acc valid).mpr ⟨ok,fit,rfl⟩
    obtain ⟨v,z,written,ev,_⟩ := issue im w sp depth acc valid h ok fit
    exact ⟨z,split.mpr ⟨t,t,v,op,checked,written,ev⟩⟩
  · intro z op
    obtain ⟨t,u,v,paid,checked,written,ev⟩ := split.mp op
    obtain ⟨tok,h⟩ := run.committed paid
    obtain ⟨ok,fit,rfl⟩ := (FlatDefaultTests.checked im w sp h acc valid).mp checked
    obtain ⟨v',z',a,c,post⟩ := issue im w sp depth acc valid h ok fit
    rw [a] at written
    cases written
    rw [c] at ev
    cases ev
    exact ⟨⟨tok,ok,fit⟩,post⟩

end Program.FlatDefaultRun
