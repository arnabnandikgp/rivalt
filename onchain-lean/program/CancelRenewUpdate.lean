import CancelRenewSequence

namespace Program.CancelRenewUpdate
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
open CancelIsolatedBank (position load)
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
open CancelFinishCommit (posted)
open CancelCrossReleaseRule (debit)
open CancelRenewTable (Edit serialized)
open CancelRenewInput (Context)
open CancelSoloBranch (visits)
variable {used : List Key} {a r l : Ptr} {ip rec layout : Raw}
open CancelRenewPrefix (prefixFrame)
open CancelRenewPosted (Posted charge changed Answers)
open CancelRenewRows (project)
open CancelArrivalReceipt (Changed)
open CancelMovementBranch (target)
open PlacementSite (site shard)
variable {d y : SvmState} {extra : List Raw} {g : Nat} {k : Key} {raw : Raw}
open CancelRenewVisits (mask Consumed beforeRecord consumed)
open CancelSequenceWire (raised)
open CancelArrivalFrame (location)
open TickRecord (update)
open CancelRenewSequence (Bumped Permit)
open CancelArrivalRule (Allowed)
variable {q next : Ptr} {ma : Raw}

def Rule (e : Governance.Env) (ip ma rec layout : Raw) (extra : List Raw) (used : List Key) :=
  Allowed e extra ip rec layout ∧ Permit e ip ma rec layout extra used

def Receipt (t y : SvmState) (ctx q r a l : Ptr) (e : Governance.Env)
    (ip ma rec layout : Raw) (extra : List Raw) (used : List Key) :=
  ∃ u w g, Changed t u w ctx r a l e ip rec layout extra used g ∧ Bumped w y q r ip ma rec layout g

theorem split :
    CancelFinishCommit.update ctx q r a l next t = .ok next y ↔
      ∃ w, CancelArrival.run ctx r a l t = .ok () w ∧
        CancelSequence.advance q r (mask w ctx) w = .ok () y := by
  rw [CancelFinishCommit.update,bind_ok_iff,OwnerContext.one]
  apply exists_congr
  intro z
  rw [bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),bind_ok_iff,OwnerContext.one]
  simp only [pure_ok_iff,true_and]
  apply and_congr_right
  intro _
  constructor
  · rintro ⟨_,step,rfl⟩
    exact step
  · intro step
    exact ⟨_,step,rfl⟩

variable {held : Ptr}
    (h : CancelArrivalInput.Input s t ctx r a l e ip rec layout held extra used)
    (margin : BytesAt t q ma.data) (size : ma.data.length = 1698)
    (sep : q.toNat+1698 ≤ r.toNat) (low : ctx.toNat+424 ≤ q.toNat)
include h margin size sep low

theorem receipt (ok : CancelFinishCommit.update ctx q r a l next t = .ok next y) :
    Rule e ip ma rec layout extra used ∧ Receipt t y ctx q r a l e ip ma rec layout extra used := by
  obtain ⟨w,arrival,seq⟩ := split.mp ok
  obtain ⟨u,g,change⟩ := CancelArrivalReceipt.receipt h arrival
  exact ⟨⟨change.allowed,((CancelRenewSequence.result change margin size h.size sep low).mp seq).1⟩,
    _,_,_,change,CancelRenewSequence.receipt change margin size h.size sep low seq⟩

theorem decision (next : Ptr) :
    (∃ y, CancelFinishCommit.update ctx q r a l next t = .ok next y) ↔
      Rule e ip ma rec layout extra used := by
  constructor
  · rintro ⟨y,ok⟩
    exact (receipt h margin size sep low ok).1
  · rintro ⟨allowed,permit⟩
    obtain ⟨w,arrival⟩ := (CancelArrivalRule.decision h).mpr allowed
    obtain ⟨u,g,change⟩ := CancelArrivalReceipt.receipt h arrival
    exact ⟨_,split.mpr ⟨w,arrival,(CancelRenewSequence.result change margin size h.size sep low).mpr
      ⟨permit,rfl⟩⟩⟩

end Program.CancelRenewUpdate
