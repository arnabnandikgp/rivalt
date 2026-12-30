import PlacePosition
import PackedRemaining

namespace Program.PlaceIndex
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open CollectSequence (bind)
variable {s t : SvmState} {ma : Raw} {p target n i : Ptr}

def start (i : Nat) := 154+96*i
def market (ma : Raw) (i : Nat) := Wire.read ma.data (start i) 4
def count (ma : Raw) := Wire.read ma.data 150 4

/-- A present result is the rightmost hit. Sixteen denotes absence, even
before testing whether the vector has room for another market. -/
def Last (ma : Raw) (wanted n i : Nat) :=
  (i = 16 ∧ ∀ j, j < n → market ma j ≠ wanted) ∨
  (i < n ∧ market ma i = wanted ∧ ∀ j, i < j → j < n → market ma j ≠ wanted)

theorem hit {wanted n i : Nat} (h : market ma n = wanted) :
    Last ma wanted (n+1) i ↔ i = n := by
  constructor
  · rintro (⟨_,no⟩|⟨lt,_,last⟩)
    · exact False.elim (no n (by omega) h)
    · by_cases ne : i = n
      · exact ne
      exact False.elim (last n (by omega) (by omega) h)
  · rintro rfl
    exact .inr ⟨by omega,h,fun j gt lt => by omega⟩

theorem miss {wanted n i : Nat} (h : market ma n ≠ wanted) :
    Last ma wanted (n+1) i ↔ Last ma wanted n i := by
  have up : ∀ j, j < n+1 → market ma j = wanted → j < n := by
    intro j lt eq
    have : j ≠ n := fun e => h (e ▸ eq)
    omega
  constructor
  · rintro (⟨eq,no⟩|⟨lt,ok,last⟩)
    · exact .inl ⟨eq,fun j hj => no j (by omega)⟩
    · exact .inr ⟨up i lt ok,ok,fun j gt hj => last j gt (by omega)⟩
  · rintro (⟨eq,no⟩|⟨lt,ok,last⟩)
    · exact .inl ⟨eq,fun j hj eq => no j (up j hj eq) eq⟩
    · exact .inr ⟨by omega,ok,fun j gt hj eq => last j gt (up j hj eq) eq⟩

theorem address (p i : Ptr) : p+154+i*96 = atOffset p (start i.toNat) := by
  rw [atOffset,start,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.ofNat_toNat,
    UInt64.add_assoc,UInt64.mul_comm i]
  rfl

theorem search (im : BytesAt s p ma.data) (len : ma.data.length = 1698) (bound : n.toNat ≤ 16) :
    PlacePosition.find p target n s = .ok i t ↔
      Last ma target.toNat n.toNat i.toNat ∧ t = s := by
  induction n using WellFounded.induction (measure UInt64.toNat).wf with
  | h n ih =>
    rw [PlacePosition.find]
    split
    · subst n
      rw [pure_ok_iff,← UInt64.toNat_inj]
      simp [Last]
    · rename_i nz
      have pos : 0 < n.toNat := by
        rw [← UInt64.toNat_inj,UInt64.toNat_zero] at nz;omega
      have sub : (n-1).toNat+1 = n.toNat := by
        rw [UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le];simpa)]
        simp;omega
      have smaller : (measure UInt64.toNat).rel (n-1) n := by
        change (n-1).toNat < n.toNat;omega
      have atId : loadU32 (p+154+(n-1)*96) 0 s =
          .ok (s.readU32 (atOffset p (start (n-1).toNat))) s := by
        rw [loadU32_ok_iff,address,UInt64.add_zero];exact ⟨rfl,rfl⟩
      have key : (s.readU32 (atOffset p (start (n-1).toNat))).toUInt64.toNat =
          market ma (n-1).toNat := by
        rw [UInt32.toNat_toUInt64]
        exact read32 im _ (by unfold start;omega)
      rw [bind atId]
      simp only [beq_iff_eq,← UInt64.toNat_inj,key]
      rw [← sub]
      split
      · rename_i yes
        rw [hit yes,pure_ok_iff,← UInt64.toNat_inj]
      · rename_i no
        rw [miss no]
        exact ih _ smaller (by omega)

end Program.PlaceIndex
