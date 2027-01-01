import CancelEntryParse

namespace Program.CancelEntryReached
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows headers)
open BankReleaseTail (Fresh flag)
open CancelWitnessTail (Clean)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height tail code : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed corrected : Bool}
open CancelClockLookup (lookup number addr order)
open CancelEntryDispatch (markers start)
open CancelIsolatedIndex (count)
open CancelClockService (slot now)
open MakerClock (ptr stamp)
open CancelEntryRoute (direct afterGate handoff)
open CancelEntry (run)
open MakerRoute (num countEq)
open CancelEntryParse (parse few)
open CancelClockResult (Handoff)

/-- Capture the post-clock state at the exact selected address. The
additional witness tests hold even for unused suffixes at this point. -/
structure Reached (s t u : SvmState) (p len height tail : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) : Prop where
  clean : Clean xs
  fresh : Fresh xs
  gate : CancelDispatch.run p height s = .ok packed t
  op : lookup p len xs packed t = .ok tail u
  fixed : Handoff s t u p len height tail xs e packed

variable (h : CancelGateRaw.Runtime s p xs len e)
include h

theorem split (got : Reached s t u p len height tail xs e packed) :
    CancelEntry.run corrected p height s = direct corrected packed p len tail xs s u := by
  have many := got.fixed.bank.input.many
  have check := (CancelEntryDispatch.accept h many).mpr ⟨got.gate,got.clean,got.fresh⟩
  rw [parse h.bank.wire many,bind check]
  exact handoff got.fixed got.op

variable (clock : PlacementBankClock.Runtime s e)
include clock

theorem success :
    CancelEntry.run corrected p height s = .ok () v ↔
      ∃ packed t u tail, Reached s t u p len height tail xs e packed ∧
        direct corrected packed p len tail xs s u = .ok () v := by
  constructor
  · intro ok
    by_cases many : 7 ≤ xs.length
    · rw [parse h.bank.wire many,bind_ok_iff] at ok
      obtain ⟨packed,t,pre,rest⟩ := ok
      obtain ⟨gate,clean,fresh⟩ := (CancelEntryDispatch.accept h many).mp pre
      have step := rest
      rw [afterGate,bind_ok_iff] at step
      obtain ⟨tail,u,op,_⟩ := step
      have got := CancelClockResult.read h gate clock op
      exact ⟨packed,t,u,tail,⟨clean,fresh,gate,op,got⟩,(handoff got op).symm.trans rest⟩
    · rw [few h.bank.wire (Nat.lt_of_not_ge many)] at ok
      contradiction
  · rintro ⟨b,t,u,q,got,ok⟩
    exact (split h got).trans ok

theorem refused :
    (∃ code t, CancelEntry.run corrected p height s = .err code t ∧
      OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s) ↔
      ¬ ∃ packed t u tail v, Reached s t u p len height tail xs e packed ∧
        direct corrected packed p len tail xs s u = .ok () v := by
  have yes : (∃ v, CancelEntry.run corrected p height s = .ok () v) ↔
      ∃ packed t u tail v, Reached s t u p len height tail xs e packed ∧
        direct corrected packed p len tail xs s u = .ok () v := by
    constructor
    · rintro ⟨v,ok⟩
      obtain ⟨b,t,u,q,got,step⟩ := (success h clock).mp ok
      exact ⟨b,t,u,q,v,got,step⟩
    · rintro ⟨b,t,u,q,v,got,step⟩
      exact ⟨v,(split h got).trans step⟩
  rw [← yes]
  cases op : CancelEntry.run corrected p height s with
  | ok x v => cases x; simp
  | err c t => simp [OwnerReceipt.visible]

end Program.CancelEntryReached
