import LaneEndEligibility

namespace Program.LaneEndStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire LaneEndCredit
variable {s t : SvmState} {m l amount : Ptr} {ma cash : Raw}

/-- The executable checks and writes counters first. The wire model writes
the payload first. Reordering disjoint stores preserves even unused bytes. -/
theorem swap (xs a b : Bytes) (i j : Nat) (apart : i + a.length ≤ j)
    (room : j + b.length ≤ xs.length) :
    put (put xs j b) i a = put (put xs i a) j b :=
  (OwnerDual.reversePut xs a b i j apart room).symm

theorem words (xs : Bytes) (a b : UInt64) (i j : Nat) (apart : i+8 ≤ j)
    (room : j+8 ≤ xs.length) :
    write64 (write64 xs j b) i a = write64 (write64 xs i a) j b :=
  swap _ _ _ _ _ (by rw [width];exact apart) (by rw [width];exact room)

end Program.LaneEndStore
