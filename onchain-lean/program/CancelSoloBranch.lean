import CancelSoloTrack

namespace Program.CancelSoloBranch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementContext (base Pointers)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i : Ptr} {m n : Nat} {corrected packed : Bool}

open CollectSequence (bind refused)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load target)
open CancelWalkBank (Tail)
open CancelPriorSetup (staged setup)
open CancelClockLookup (depth)
open CollectView (View)
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before finish)
open CancelClockLookup (order addr)
open IndividualRead (terms Codec)
open PackedBytes (atOffset)
open RestingBalance (opened)


open CancelSoloRule (Request Eligible)
open CancelSoloLaunch (Ready Service)
open CancelFinishBranch (assess required)
open PlacementMemberKeep (Local)
open CancelIsolatedSelection (Chosen)
variable {supply : RiskWire.Keys} {dom pid first num clock : Ptr}
open CancelSoloInput (request Canonical)
open CancelFinishBoth (Check)
open CancelSoloTrack (marked)
open CancelFinishInput (row)
open CancelFinishRelease (Written rev)
open CancelFinishBranch (available)

def Permit (r : Request) (needed : Bool) := needed = true → Canonical r ∧ Eligible r
def visits (r : Request) (needed : Bool) (used : List Key) :=
  if needed then marked r used else used

def Answers (r : Request) (z : SvmState) (ctx a : Ptr) (needed : Bool) :=
  needed = true → Canonical r ∧ Service r z ctx a

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (sel : Selected s u v p xs e i)
    (room : 1144 ≤ v.stackSp.toNat) (suffix : Tail xs keys)
    (chosen : Chosen s p xs e i)
    (pending : 0 < CancelMovementSlot.count (position s p xs i))
    (op : before p (base v) xs i (state v u p len xs i) = .ok () z)
    (svc : Answers (request s p xs i e supply) z (base v) (dataPtr (cursor p xs i))
      (required corrected packed s p len xs e))
include h got sel room suffix chosen pending op svc

theorem decision :
    (∃ w, Check s z w p len i (base v) xs e corrected packed) ↔
    Permit (request s p xs i e supply) (required corrected packed s p len xs e) := by
  by_cases needed : required corrected packed s p len xs e = true
  · obtain ⟨canonical,answers⟩ := svc needed
    have iff := CancelSoloInput.decision h got sel room suffix chosen pending op answers
    constructor
    · rintro ⟨w,check⟩ _
      rcases check with ⟨_,test⟩|⟨bad,_⟩
      · exact ⟨canonical,iff.mp ⟨w,test⟩⟩
      · exact False.elim (Bool.noConfusion (needed.symm.trans bad))
    · intro ok
      obtain ⟨w,test⟩ := iff.mpr (ok needed).2
      exact ⟨w,.inl ⟨needed,test⟩⟩
  · exact ⟨fun _ yes => (needed yes).elim,
      fun _ => ⟨z,.inr ⟨Bool.eq_false_iff.mpr needed,rfl⟩⟩⟩

theorem receipt (check : Check s z w p len i (base v) xs e corrected packed) :
    let r := request s p xs i e supply
    let needed := required corrected packed s p len xs e
    Permit r needed ∧ View w (base v) r.extra (visits r needed [target s p xs]) ∧
    ∃ n, n ≤ 336 ∧ CollectView.Effect z w (base v) n := by
  have pre := CancelSoloInput.ready h got sel room suffix chosen pending op supply
  refine ⟨(decision h got sel room suffix chosen pending op svc).mp ⟨_,check⟩,?_⟩
  rcases check with ⟨needed,test⟩|⟨direct,rfl⟩
  · unfold assess at test
    have code : CancelKeeperWalk.isolated (base v) (dataPtr (cursor p xs i))
        (CancelSoloRule.reserved (request s p xs i e supply)) z = .ok () w := by
      rw [show CancelSoloRule.reserved (request s p xs i e supply) =
        word (position s p xs i) 137 from rfl]
      exact test
    obtain ⟨_,seen,k,bound,effect⟩ := CancelSoloTrack.receipt pre (svc needed).2 code
    rw [visits,ite_eq_left needed]
    exact ⟨seen,_,by omega,effect⟩
  · rw [visits,ite_eq_right (Bool.eq_false_iff.mp direct)]
    exact ⟨pre.view,0,by decide,CollectView.same (BankObserved.initial _) _⟩

end Program.CancelSoloBranch
