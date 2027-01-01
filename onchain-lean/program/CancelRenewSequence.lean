import CancelRenewVisits
import CancelSequenceWire

namespace Program.CancelRenewSequence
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

def Permit (e : Governance.Env) (ip ma rec layout : Raw) (extra : List Raw) (used : List Key) :=
  Consumed e ip rec layout extra used ∧
  (word rec 108).toNat+1 < 2^64 ∧ (word ma 101).toNat+1 < 2^64

structure Bumped (w y : SvmState) (m r : Ptr) (ip ma rec layout : Raw) (g : Nat) : Prop where
  effect : CancelSequenceFrame.Effect w y m r
  margin : BytesAt y m (raised ma.data 101)
  execution : BytesAt y r (raised (update rec (location ip layout g)).data 108)
  nonce : y.readU64 (r+116) = word rec 116

variable {ma : Raw} {q : Ptr}
    (change : Changed t u w ctx r a l e ip rec layout extra used g)
    (margin : BytesAt t q ma.data) (size : ma.data.length = 1698)
    (width : rec.data.length = 124) (sep : q.toNat+1698 ≤ r.toNat)
    (low : ctx.toNat+424 ≤ q.toNat)
include change margin size width sep low

theorem parent : BytesAt w q ma.data := by
  have len := TickRecord.size width (CancelArrivalFrame.widthOf ip layout g)
  have fit := change.effect.record.fits
  apply FundEvent.move margin
  intro j ge lt
  exact beforeRecord change (by omega) (by omega) (by omega)

theorem result :
    CancelSequence.advance q r (mask w ctx) w = .ok () y ↔
      Permit e ip ma rec layout extra used ∧ y = CancelSequenceResult.written w q r := by
  have len := TickRecord.size width (CancelArrivalFrame.widthOf ip layout g)
  have fit := change.effect.record.fits
  have im := parent change margin size width sep low
  have key : w.readU64 (q+101) = word ma 101 := OwnerRead.wordAt im 101 (by omega)
  rw [CancelSequenceResult.result (by omega) (by omega),CancelSequenceResult.allowed,
    CancelSequenceResult.fits,CancelSequenceResult.fits,change.sequence,key,consumed change,Permit]

theorem receipt (ok : CancelSequence.advance q r (mask w ctx) w = .ok () y) :
    Bumped w y q r ip ma rec layout g := by
  have len := TickRecord.size width (CancelArrivalFrame.widthOf ip layout g)
  obtain ⟨fr,first,last⟩ := CancelSequenceWire.receipt (parent change margin size width sep low)
    change.effect.record (by omega) len (by omega) ok
  exact ⟨fr,first,last,fr.nonce.trans change.nonce⟩

end Program.CancelRenewSequence
