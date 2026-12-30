import LaneEndEligibility

namespace Program.LaneEndStore
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire LaneEndCredit
variable {s t : SvmState} {m l amount : Ptr} {ma cash : Raw}

/-- The executable checks and writes counters first. The wire model writes
the payload first. Reordering disjoint stores preserves even unused bytes. -/
theorem swap (xs a b : Bytes) (i j : Nat) (apart : i + a.length ≤ j)
    (room : j + b.length ≤ xs.length) :
    put (put xs j b) i a = put (put xs i a) j b := by
  have front : (put xs j b).take i = xs.take i := by
    have h := (overwrite xs b j room).2.1
    simpa only [List.take_take,Nat.min_eq_left (by omega : i ≤ j)]
      using congrArg (List.take i) h
  have back : (put xs i a).drop (j+b.length) = xs.drop (j+b.length) := by
    have h := (overwrite xs a i (by omega)).2.2.2
    obtain ⟨k,hk⟩ := Nat.exists_eq_add_of_le (show i+a.length ≤ j+b.length by omega)
    rw [hk,← List.drop_drop,h,List.drop_drop]
  have piece : (put xs i a).take j =
      xs.take i ++ a ++ (xs.drop (i+a.length)).take (j-(i+a.length)) := by
    have small : i ≤ xs.length := by omega
    have len : (xs.take i ++ a).length = i+a.length := by simp [Nat.min_eq_left small]
    have hi : (put xs i a).take (i+a.length) = xs.take i ++ a := by
      unfold put
      rw [← len,List.take_left]
    have h := @List.take_add UInt8 (put xs i a) (i+a.length) (j-(i+a.length))
    rw [Nat.add_sub_of_le apart,hi,(overwrite xs a i (by omega)).2.2.2] at h
    exact h
  rw [put.eq_def (put xs j b),front,put.eq_def (put xs i a),piece,back]
  unfold put
  rw [List.drop_append_of_le_length (by rw [List.length_append,List.length_take];omega),
    List.drop_append_of_le_length (by rw [List.length_take];omega),List.drop_take]
  simp only [List.append_assoc]

theorem words (xs : Bytes) (a b : UInt64) (i j : Nat) (apart : i+8 ≤ j)
    (room : j+8 ≤ xs.length) :
    write64 (write64 xs j b) i a = write64 (write64 xs i a) j b :=
  swap _ _ _ _ _ (by rw [width];exact apart) (by rw [width];exact room)

end Program.LaneEndStore
