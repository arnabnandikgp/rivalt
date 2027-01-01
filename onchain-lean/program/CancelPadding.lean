import CancelSave
import CancelStores

namespace Program.CancelPadding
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

def padded (xs : Bytes) (n : Nat) (packed : Bool) :=
  if packed then xs.take n ++ List.replicate (390-n) 0 else xs

theorem zeros (s : SvmState) (q : Ptr) (n : Nat)
    (nz : 0 < q.toNat) (fit : q.toNat+n ≤ 2^64) :
    ∃ t, memset q 0 (UInt64.ofNat n) s = .ok () t ∧
      Chunk s t q n (List.replicate n 0) := by
  have ne : q ≠ 0 := by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega
  let t := {s with mem := memFillBytes s.mem q 0 n}
  refine ⟨t,?_,List.length_replicate,⟨⟨by rw [List.length_replicate];exact fit,?_⟩,?_,rfl⟩,rfl⟩
  · rw [memset,sysMemset,beq_eq_false_iff_ne.mpr ne,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    rfl
  · intro i hi
    rw [List.length_replicate] at hi
    rw [List.getElem_replicate]
    have yes : (q+UInt64.ofNat i-q).toNat < n := by
      rw [UInt64.add_comm,UInt64.add_sub_cancel,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
      exact hi
    exact ite_eq_left yes
  · intro z no
    rw [List.length_replicate] at no
    unfold inSpanNat at no
    have a := q.toNat_lt
    have b := z.toNat_lt
    have miss : ¬ (z-q).toNat < n := by
      rw [UInt64.toNat_sub]
      by_cases lt : z.toNat < q.toNat
      · rw [Nat.mod_eq_of_lt (by omega)];omega
      · rw [Nat.mod_eq_sub_mod (by omega),Nat.mod_eq_of_lt (by omega)];omega
    exact ite_eq_right miss

theorem packedRow (im : BytesAt s p xs) (len : xs.length = 390)
    (pos : 0 < n) (short : n < 390) :
    ∃ t, memset (p+UInt64.ofNat n) 0 (UInt64.ofNat (390-n)) s = .ok () t ∧
      Chunk s t p 390 (padded xs n true) := by
  have fit := im.fits
  rw [len] at fit
  have q : (p+UInt64.ofNat n).toNat = p.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
  obtain ⟨t,op,c⟩ := zeros s (p+UInt64.ofNat n) (390-n) (by omega) (by omega)
  have old := FundChunk.part im 0 n (by omega) pos
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,List.drop_zero] at old
  have a : Chunk s s p n (xs.take n) :=
    ⟨by rw [List.length_take,len,Nat.min_eq_left (by omega)],⟨old,fun _ _ => rfl,rfl⟩,rfl⟩
  have out := a.join c rfl (by omega)
  rw [Nat.add_sub_of_le (by omega : n ≤ 390)] at out
  exact ⟨t,op,out⟩

end Program.CancelPadding
