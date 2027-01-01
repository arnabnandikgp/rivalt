import CrossDeficitSteps

namespace Program.CrossDeficitRaised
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

open CrossDeficitPlan (step sequence)
open CrossDeficitCounters (Raised Input room)
variable {s t : SvmState} {ma q : Ptr} {bytes : Bytes}

def candidate (b : Bundle) (bytes : Bytes) : Bundle :=
  {b with s := {b.s with raw := {b.s.raw with data := bytes}}}

/-- The in-place sorted hold vector may have changed by the time the counters
are checked. Neither the original session image nor spare space is required. -/
structure Fields (s : SvmState) (ma q : Ptr) (b : Bundle) (bytes : Bytes) : Prop where
  margin : BytesAt s ma b.ma.raw.data
  session : BytesAt s q bytes
  wide : 162 ≤ b.ma.raw.data.length
  size : 103 ≤ bytes.length
  counter : s.readU64 (q+90) = word b.s.raw 90
  apart : ma.toNat+b.ma.raw.data.length ≤ q.toNat

theorem currentStep (h : Fields s ma q b bytes) : step (candidate b bytes) = step b := by
  have := h.size
  have eq : s.readU64 (q+90) = word (candidate b bytes).s.raw 90 :=
    OwnerRead.wordAt (raw:=(candidate b bytes).s.raw) h.session 90 (by exact Nat.le_trans (by decide) h.size)
  rw [step,step,← eq,h.counter]

theorem checked (h : Fields s ma q b bytes) :
    ((∃ t, CrossDeficit.advance q ma s = .ok () t) ↔ room b) ∧
    (∀ t, CrossDeficit.advance q ma s = .ok () t → Raised s t ma q b) := by
  have initial : Input s ma q (candidate b bytes) := ⟨h.margin,h.session,h.wide,h.size⟩
  obtain ⟨both,out⟩ := CrossDeficitCounters.effect initial h.apart
  rw [room,currentStep h] at both
  refine ⟨both,fun t op => ?_⟩
  obtain ⟨counter,revision,frame,level,quiet⟩ := out t op
  rw [currentStep h] at counter
  exact ⟨counter,revision,frame,level,quiet⟩

end Program.CrossDeficitRaised
