import CancelClockBank

namespace Program.CancelClockLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open MakerClock (ptr start stamp)
open CollectSequence (bind refused)
variable {s t u v w : SvmState} {p len height tail out : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool} {used : Nat}

open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open CancelClockService (slot now Read)
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CancelIsolatedIndex (count)

def depth (packed : Bool) : Nat := if packed then 584 else 560
def lookup (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  if packed then CancelPackedLookupInput.run p len xs else CancelLookupInput.run p len xs
def number (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  if packed then CancelPackedLookupInput.signed s p len xs else word (rows s p xs).order 42
def addr (p : Ptr) (xs : List SerializedAccSpec) (packed : Bool) (id : Ptr) :=
  if packed then CancelPackedLookupInput.address p xs id else dataPtr (accPtr p xs 6)
def order (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (packed : Bool) (id : Ptr) :=
  if packed then CancelPackedLookupInput.record s p xs id else (rows s p xs).order
def Ready (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) :=
  if packed then CancelPackedLookupDecision.Ready s t p xs len e
  else CancelLookupDecision.Ready s t p xs len e

/-- The address response remains the one observed at the post-gate
state. The order image and its terms are live after the clock write. -/
structure Accepted (s t u : SvmState) (p len tail : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) : Prop where
  ready : Ready s t p len xs e packed
  clock : Read s u e (depth packed)
  offset : let id := number s p len xs packed
           tail = atOffset (addr p xs packed id) (terms (order s p xs packed id))
  image : let id := number s p len xs packed
          BytesAt (stamp u) (addr p xs packed id) (order s p xs packed id).data
  length : (order s p xs packed (number s p len xs packed)).data.length = 390
  codec : Codec (order s p xs packed (number s p len xs packed))
  stored : let id := number s p len xs packed
           word (order s p xs packed id) 42 = id
  margin : key (order s p xs packed (number s p len xs packed)) 10 = (rows s p xs).ma.account.key
  linked : CancelLookupLink.Linked (order s p xs packed (number s p len xs packed))
    (rows s p xs).exec (rows s p xs).market

variable (h : CancelGateRaw.Runtime s p xs len e)
    (gate : CancelDispatch.run p height s = .ok packed t)
    (clock : PlacementBankClock.Runtime s e)
include h gate clock

theorem checked :
    (∃ u, lookup p len xs packed t = .ok tail u) ↔
      Ready s t p len xs e packed ∧
        tail = atOffset (addr p xs packed (number s p len xs packed))
          (terms (order s p xs packed (number s p len xs packed))) := by
  have space := clock.room
  cases packed
  · exact CancelLookupResult.checked h gate (by omega)
  · exact CancelPackedLookupResult.checked h gate (by omega)

theorem accepted (op : lookup p len xs packed t = .ok tail u) :
    Accepted s t u p len tail xs e packed := by
  have space := clock.room
  have fixed := CancelGateRaw.input h
    ((CancelDispatchResult.checked h height packed).iff.mp ⟨t,gate⟩).2.1
  cases packed
  · obtain ⟨valid,eq,loaded⟩ := CancelLookupResult.read h gate (by omega) op
    have rd := CancelClockService.checked clock h.bank.low loaded.frame (by decide) (by decide)
    have row := CancelLookupInput.image fixed rd.frame valid.1.1
    exact ⟨valid,rd,eq,row.bytes,loaded.size,loaded.codec,rfl,valid.2.1,valid.2.2.2.2⟩
  · obtain ⟨valid,eq,loaded⟩ := CancelPackedLookupResult.read h gate (by omega) op
    have rd := CancelClockService.checked clock h.bank.low loaded.frame (by decide) (by decide)
    have page := CancelPackedLookupInput.image fixed rd.frame valid.prepared.2.1
    have row := CancelPickResult.loaded page.bytes loaded.width valid.selected
    exact ⟨valid,rd,eq,row.image,row.size,row.codec,row.signed,row.margin.trans valid.margin,
      valid.linked⟩

end Program.CancelClockLookup
