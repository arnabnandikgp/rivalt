import PackedPick
import PlaceOutcome

namespace Program.PackedBlank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open CollectSequence (bind)
variable {s t : SvmState} {p n : Ptr} {msg : Bytes} {off : Nat}

def Zero (msg : Bytes) (off n : Nat) := ∀ j, j < n → PlaceShape.bit msg (off+j) = 0

theorem blank (im : BytesAt s p msg) (fit : off+n.toNat ≤ msg.length) :
    PackedPick.blank (atOffset p off) n s = .ok () t ↔ Zero msg off n.toNat ∧ t = s := by
  induction n using WellFounded.induction (measure UInt64.toNat).wf generalizing t with
  | h n ih =>
    rw [PackedPick.blank]
    split
    · subst n;rw [pure_ok_iff];simp [Zero]
    · rename_i nz
      have pos : 0 < n.toNat := by
        rw [← UInt64.toNat_inj,UInt64.toNat_zero] at nz;omega
      have sub : (n-1).toNat = n.toNat-1 :=
        UInt64.toNat_sub_of_le n 1 (by rw [UInt64.le_iff_toNat_le];simpa)
      have smaller : (measure UInt64.toNat).rel (n-1) n := by
        change (n-1).toNat < n.toNat;omega
      have read : loadU8 (atOffset p off) (n-1) s =
          .ok (PlaceShape.bit msg (off+(n-1).toNat)) s := by
        have rd : s.readU8 (atOffset p off+(n-1)) = PlaceShape.bit msg (off+(n-1).toNat) := by
          rw [PackedBytes.add];exact PlaceShape.byteAt im _ (by omega)
        rw [← rd];rfl
      rw [bind read,bind_ok_iff,OwnerContext.one]
      simp only [require_ok_iff,beq_iff_eq]
      constructor
      · rintro ⟨_,⟨last,rfl⟩,prior⟩
        obtain ⟨all,same⟩ := (ih _ smaller (t := t) (by omega)).mp prior
        refine ⟨?_,same⟩
        intro j hj
        by_cases eq : j = (n-1).toNat
        · rw [eq];exact last
        exact all j (by omega)
      · rintro ⟨all,same⟩
        subst t
        exact ⟨s,⟨all _ (by omega),rfl⟩,(ih _ smaller (t := s) (by omega)).mpr
          ⟨fun j hj => all _ (by omega),rfl⟩⟩

end Program.PackedBlank
