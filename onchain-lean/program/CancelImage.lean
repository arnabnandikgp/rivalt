import CancelPadding
import PlaceClear

namespace Program.CancelImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open RestingBalance (opened held readWord status)
open CancelFunds (active release)
open CollectSequence (bind refused)
variable {s t u : SvmState} {p expected total amount revision risk fee : Ptr}
    {row : Raw} {j : Nat} {expired : Bool}

open CancelFundsRead (Allowed fields)

open FundChunk (Chunk)
open CancelFunds (close)
variable {n : Nat} {xs ys : Bytes}

open CancelStores (image state)
open CancelSave (pad save signal)
variable {packed : Bool}

open CancelPadding (padded)

theorem place (p : Ptr) (size : j+57 ≤ 390) :
    p+390-(atOffset p j+57) = UInt64.ofNat (390-(j+57)) := by
  have split : p+390 = UInt64.ofNat (390-(j+57))+(atOffset p j+57) := by
    rw [UInt64.add_comm (UInt64.ofNat (390-(j+57))),atOffset,UInt64.add_assoc,
      UInt64.add_assoc p,← UInt64.add_assoc (UInt64.ofNat j)]
    change p+390 = p+(UInt64.ofNat j+UInt64.ofNat 57+UInt64.ofNat (390-(j+57)))
    rw [← UInt64.ofNat_add,← UInt64.ofNat_add,Nat.add_sub_of_le size]
    rfl
  rw [split,UInt64.add_sub_cancel]

theorem padding (im : BytesAt s p xs) (len : xs.length = 390)
    (bound : j+57 ≤ 390) (packed : Bool) :
    ∃ t, pad p (atOffset p j) packed s = .ok () t ∧
      Chunk s t p 390 (padded xs (j+57) packed) := by
  have self : Chunk s s p 390 xs := ⟨len,⟨im,fun _ _ => rfl,rfl⟩,rfl⟩
  cases packed
  · exact ⟨s,rfl,self⟩
  rw [pad]
  rw [place p bound]
  by_cases eq : j+57 = 390
  · rw [eq,Nat.sub_self]
    refine ⟨s,rfl,?_⟩
    simpa [padded,List.take_of_length_le (show xs.length ≤ 390 by omega)] using self
  · have ne : UInt64.ofNat (390-(j+57)) ≠ 0 := by
      rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
      change 390-(j+57) ≠ 0
      omega
    obtain ⟨t,op,h⟩ := CancelPadding.packedRow (n:=j+57) im len (by omega) (by omega)
    refine ⟨t,?_,h⟩
    have size : (UInt64.ofNat (390-(j+57))).toNat = 390-(j+57) := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    have ok : UInt64.ofNat (390-(j+57)) ≤ 390 := by
      rw [UInt64.le_iff_toNat_le,show (390:Ptr).toNat = 390 by rfl];omega
    have same : UInt64.ofNat (390-(j+57)) &&& 511 = UInt64.ofNat (390-(j+57)) := by
      rw [← UInt64.toNat_inj,UInt64.toNat_and,show (511:Ptr).toNat = 2^9-1 by rfl,
        Nat.and_two_pow_sub_one_eq_mod,
        Nat.mod_eq_of_lt (by omega)]
    rw [bne_iff_ne.mpr ne,PackedBytes.add,decide_eq_true ok,same]
    exact op

def result (xs : Bytes) (j : Nat) (revision : Ptr) (expired packed : Bool) :=
  padded (image xs j revision expired) (j+57) packed

theorem saved (im : BytesAt s p xs) (len : xs.length = 390)
    (bound : j+57 ≤ 390) (revision : Ptr) (expired packed : Bool) :
    ∃ t, save p (atOffset p j) revision expired packed s = .ok () t ∧
      Chunk s t p 390 (result xs j revision expired packed) := by
  have h := CancelStores.stored im (by rw [len];exact bound : j+57 ≤ xs.length) revision expired
  rw [len] at h
  obtain ⟨t,op,out⟩ := padding h.write.data h.len bound packed
  exact ⟨t,by rw [save,bind (CancelStores.run ..),op],PlaceClear.overlay h out⟩

end Program.CancelImage
