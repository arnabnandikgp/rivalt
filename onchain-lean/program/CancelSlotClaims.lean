import CancelSlotWire
import RestingBook

namespace Program.CancelSlotClaims
open LeanSVM LeanSVM.Verify Venue Wire
open OrderRights (Claim reserved)
open RestingBook (book value)
open CancelSlotResult (Effect allowed)
variable {s t : SvmState} {p held : Ptr} {pre post : List Claim} {selected : Claim}

/-- The ledger hypothesis connects the selected live row to the slot.
The proof allows zero holds and equal amounts. The runtime checks
only the reservation and order counters. -/
theorem siblings (room : p.toNat+96 ≤ 2^64)
    (amount : (s.readU64 (p+84)).toNat = reserved (book pre (some selected) post))
    (orders : (s.readU32 (p+92)).toNat = (book pre (some selected) post).length)
    (current : held.toNat = selected.held) :
    ∃ t, CancelSlot.change p held s = .ok () t ∧ Effect s t p held ∧
      (t.readU64 (p+84)).toNat = reserved (pre++post) ∧
      (t.readU32 (p+92)).toNat = (pre++post).length := by
  rw [RestingBook.sum] at amount
  have one : value (some selected) = selected.held := by simp [value,reserved]
  have bound := RestingBook.closeFits pre post (some selected) none
  have positive : 0 < (s.readU32 (p+92)).toNat := by rw [orders];exact bound
  have valid : allowed s p held := ⟨by omega,positive⟩
  obtain ⟨u,op⟩ := CancelSlotResult.admitted.mpr valid
  have out := CancelSlotResult.stored room op
  have released := out.released
  have count := out.count
  refine ⟨u,op,out,?_,?_⟩
  · rw [reserved,List.map_append,List.sum_append]
    unfold reserved at amount
    omega
  · simp only [book,List.length_append,Option.toList_some,List.length_cons,List.length_nil] at orders
    rw [List.length_append]
    omega

theorem zeroHold (room : p.toNat+96 ≤ 2^64)
    (live : 0 < (s.readU32 (p+92)).toNat) :
    ∃ t, CancelSlot.change p 0 s = .ok () t ∧ t.readU64 (p+84) = s.readU64 (p+84) ∧
      (t.readU32 (p+92)).toNat + 1 = (s.readU32 (p+92)).toNat := by
  have valid : allowed s p 0 := ⟨Nat.zero_le _,live⟩
  obtain ⟨u,op⟩ := CancelSlotResult.admitted.mpr valid
  have out := CancelSlotResult.stored room op
  exact ⟨u,op,UInt64.toNat_inj.mp out.released,out.count⟩

end Program.CancelSlotClaims
