import CancelClockResult

namespace Program.CancelClockRoute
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

open CancelClockLookup (depth lookup number addr order Accepted)

variable {α : Type}

/-- Proof-only inline continuation. Arguments are the raw suffix
cursor, remaining count, row, terms, ID, revision, slot and time word. -/
abbrev Next (α : Type) := Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → Ptr → SolanaM α

def readId (p : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  if packed then loadU64 (OwnerPair.message p xs) 16 else loadU64 (dataPtr (accPtr p xs 6)) 42

def resume (p : Ptr) (xs : List SerializedAccSpec) (packed : Bool)
    (tail : Ptr) (next : Next α) : SolanaM α := do
  let clock ← CancelClock.read
  let slot ← loadU64 clock 0
  let time ← loadU64 clock 32
  let revision ← loadU64 (OwnerPair.message p xs) 8
  let id ← readId p xs packed
  let first ← AccountView.nextCursor (accPtr p xs 6)
  next first (count xs) (addr p xs packed id) tail id revision slot time

def run (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) (next : Next α) :=
  lookup p len xs packed >>= fun q => resume p xs packed q next

def direct (s u : SvmState) (p len tail : Ptr) (xs : List SerializedAccSpec)
    (packed : Bool) (next : Next α) :=
  let id := number s p len xs packed
  next (accPtr p xs 7) (count xs) (addr p xs packed id) tail id
    (CancelShape.revision (BankWire.message s p xs len)) (slot u) (now u) (stamp u)

theorem handoff (got : CancelClockResult.Handoff s t u p len height tail xs e packed)
    (next : Next α) : resume p xs packed tail next u = direct s u p len tail xs packed next := by
  have req : readId p xs packed (stamp u) = .ok (number s p len xs packed) (stamp u) := by
    cases packed
    · exact got.stored
    · exact got.signed rfl
  have rd := got.lookup.clock
  rw [resume,bind rd.ok,bind rd.slotWord,bind rd.timeWord,bind got.bank.revision,
    bind req,bind got.bank.cursor]
  rfl

variable (h : CancelGateRaw.Runtime s p xs len e)
    (gate : CancelDispatch.run p height s = .ok packed t)
    (clock : PlacementBankClock.Runtime s e)
include h gate clock

/-- No repeated dispatch. The next step starts in exactly the clock
state, even when it goes on to return an error. -/
theorem checked (op : lookup p len xs packed t = .ok tail u) (next : Next α) :
    run p len xs packed next t = direct s u p len tail xs packed next := by
  rw [run,bind op]
  exact handoff (CancelClockResult.read h gate clock op) next

theorem success {result : α} (next : Next α) :
    run p len xs packed next t = .ok result v ↔
      ∃ q z, lookup p len xs packed t = .ok q z ∧
        CancelClockResult.Handoff s t z p len height q xs e packed ∧
        direct s z p len q xs packed next = .ok result v := by
  constructor
  · intro ok
    rw [run,bind_ok_iff] at ok
    obtain ⟨q,z,op,rest⟩ := ok
    have got := CancelClockResult.read h gate clock op
    exact ⟨q,z,op,got,(handoff got next).symm.trans rest⟩
  · rintro ⟨q,z,op,_,endAt⟩
    exact (checked h gate clock op next).trans endAt

end Program.CancelClockRoute
