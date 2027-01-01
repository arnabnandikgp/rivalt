import PlaceRow
import PlaceWritten

namespace Program.PlaceClear
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundChunk (Chunk)
variable {s t u : SvmState} {p : Ptr} {n : Nat} {xs ys : Bytes}

theorem clear (p : Ptr) (s : SvmState) (nz : p ≠ 0) (fit : p.toNat+390 ≤ 2^64) :
    ∃ t, memset p 0 390 s = .ok () t ∧ Chunk s t p 390 (List.replicate 390 0) := by
  let t := {s with mem := memFillBytes s.mem p 0 390}
  refine ⟨t,?_,List.length_replicate,⟨⟨by rw [List.length_replicate];exact fit,?_⟩,?_,rfl⟩,rfl⟩
  · rw [memset,sysMemset,beq_eq_false_iff_ne.mpr nz];rfl
  · intro i hi
    rw [List.length_replicate] at hi
    rw [List.getElem_replicate]
    have yes : (p+UInt64.ofNat i-p).toNat < 390 := by
      rw [UInt64.add_comm,UInt64.add_sub_cancel,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
      exact hi
    exact ite_eq_left yes
  · intro z no
    rw [List.length_replicate] at no
    unfold inSpanNat at no
    have b := p.toNat_lt
    have d := z.toNat_lt
    have miss : ¬ (z-p).toNat < 390 := by
      rw [UInt64.toNat_sub]
      by_cases lt : z.toNat < p.toNat
      · rw [Nat.mod_eq_of_lt (by omega)];omega
      · rw [Nat.mod_eq_sub_mod (by omega),Nat.mod_eq_of_lt (by omega)];omega
    exact ite_eq_right miss

theorem suffix (im : BytesAt s p xs) (length : xs.length = 390)
    (h : Chunk s t p n ys) (small : n ≤ 390) :
    Chunk s t p 390 (ys ++ xs.drop n) := by
  have total : (ys ++ xs.drop n).length = 390 := by
    rw [List.length_append,h.len,List.length_drop,length];omega
  have fit := im.fits
  rw [length] at fit
  refine ⟨total,⟨⟨by rw [total];exact fit,?_⟩,?_,h.write.quiet⟩,h.level⟩
  · intro i hi
    have bound := hi
    rw [total] at bound
    by_cases before : i < ys.length
    · rw [List.getElem_append_left before,h.write.data.data]
    rw [List.getElem_append_right (by omega),List.getElem_drop]
    have len := h.len
    have eq : n + (i - ys.length) = i := by omega
    have loc : (p+UInt64.ofNat i).toNat = p.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    rw [h.frame _ (by unfold inSpanNat;omega),im.data _ (by omega)]
    simp only [eq]
  · intro z no
    rw [total] at no
    exact h.frame _ (by unfold inSpanNat at *;omega)

theorem overlay (a : Chunk s t p 390 xs) (b : Chunk t u p 390 ys) : Chunk s u p 390 ys := by
  refine ⟨b.len,⟨b.write.data,?_,b.write.quiet.trans a.write.quiet⟩,b.level.trans a.level⟩
  intro z no
  rw [b.len] at no
  exact (b.frame z no).trans (a.frame z no)

end Program.PlaceClear
