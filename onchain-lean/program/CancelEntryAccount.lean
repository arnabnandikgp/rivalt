import CancelEntryIsolated

namespace Program.CancelEntryAccount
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
open CancelEntryReached (Reached)
open CancelIsolatedBank (load position Hit Valid Service)
open CancelIsolatedResult (Loaded)
open CancelIsolatedIndex (cursor)
open CancelIsolatedPath (prior commit persist)
open CancelRightsTime (due)
variable {i : Ptr} {w : SvmState} {keys : Nat → Key}
open CancelEntryIsolated (select resume route)
open CancelIsolatedSelection (Chosen Tail)

structure Selected (s u v : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (i : Ptr) : Prop where
  frame : Frame (stamp u) v 112
  hit : Hit s p xs i
  loaded : Loaded v p xs i e (rows s p xs).ma (position s p xs i)
    (rows s p xs).exec (rows s p xs).market

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (room : 112 ≤ (stamp u).stackSp.toNat)
    (svc : Service s (stamp u) p len xs e)
include h got room svc

theorem loaded (op : load p len xs (stamp u) = .ok i v) : Selected s u v p xs e i := by
  obtain ⟨frame,hit,im⟩ := CancelIsolatedResult.readback h got.fixed.bank.gate.2
    got.fixed.bank.frame room svc op
  exact ⟨frame,hit,im⟩

theorem chosen (all : Tail xs keys) :
    (∃ v, load p len xs (stamp u) = .ok i v) ↔ Chosen s p xs e i :=
  CancelIsolatedSelection.accepted all got.fixed.bank.gate.2 h got.fixed.bank.frame room svc

variable (mode : byte (rows s p xs).ma 78 = 0)
include mode

theorem enter (op : load p len xs (stamp u) = .ok i v) :
    CancelEntry.run corrected p height s =
      resume corrected packed p len tail i xs e s u (cursor p xs i) v := by
  have use := (loaded h got room svc op).loaded.advance
  rw [route h got mode,select,bind op,bind use]

theorem success :
    CancelEntry.run corrected p height s = .ok () w ↔
      ∃ i v, load p len xs (stamp u) = .ok i v ∧ Selected s u v p xs e i ∧
        resume corrected packed p len tail i xs e s u (cursor p xs i) v = .ok () w := by
  constructor
  · intro yes
    have step := yes
    rw [route h got mode,select,bind_ok_iff] at step
    obtain ⟨i,v,op,_⟩ := step
    exact ⟨i,v,op,loaded h got room svc op,(enter h got room svc mode op).symm.trans yes⟩
  · rintro ⟨i,v,op,_,yes⟩
    exact (enter h got room svc mode op).trans yes

theorem absent (all : Tail xs keys) (no : ∀ i, ¬Chosen s p xs e i) :
    ∃ code v, CancelEntry.run corrected p height s = .err code v ∧ traceOf v = traceOf s := by
  cases op : load p len xs (stamp u) with
  | err code v => exact ⟨code,v,CancelEntryIsolated.stopped h got mode op⟩
  | ok i v => exact (no i ((chosen h got room svc all).mp ⟨v,op⟩)).elim

end Program.CancelEntryAccount
