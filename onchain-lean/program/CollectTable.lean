import CollectCall

namespace Program.CollectTable
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput

/-! Use the input region as the lower bound on every account field.
The real program's stack can grow below this bound. -/
def input (s : SvmState) := {s with stackSp := ACC_MEM_LO}

def Table (s : SvmState) (p : Ptr) : List Raw → Prop
  | [] => True
  | x :: xs => Image (input s) p x ∧ p.toNat+331 < 2^64 ∧ Table s (following p x) xs

variable {s t : SvmState} {p n : Ptr} {x : Raw} {xs : List Raw}

theorem moved (stable : Stable s t) (a : Image (input s) p x) : Image (input t) p x := by
  have frame : OwnerScratch.Below (input s) (input t) ACC_MEM_LO := ⟨rfl,stable⟩
  refine ⟨OwnerAdmission.metaAfter a.info frame (Nat.le_refl _),a.above,
    OwnerScratch.keepInput a.bytes a.above frame,?_,a.flag,a.dataAccount⟩
  have flag : (input t).readU8 (p+ABI.accIsWritableOffset) =
      (input s).readU8 (p+ABI.accIsWritableOffset) := stable _ a.flag
  rw [flag];exact a.writable

theorem unchanged (stable : Stable s t) (tab : Table s p xs) : Table t p xs := by
  induction xs generalizing p with
  | nil => trivial
  | cons x xs ih => exact ⟨moved stable tab.1,tab.2.1,ih tab.2.2⟩

theorem image (a : Image (input s) p x) (low : s.stackSp.toNat ≤ 0x400000000) :
    Image s p x := by
  have frame : OwnerScratch.Below (input s) s s.stackSp := ⟨rfl,fun _ _ => rfl⟩
  have le : s.stackSp.toNat ≤ (input s).stackSp.toNat := low
  exact ⟨OwnerAdmission.metaAfter a.info frame le,Nat.le_trans le a.above,
    OwnerScratch.keepInput a.bytes a.above frame,a.writable,
    Nat.le_trans le a.flag,a.dataAccount⟩

theorem entry (a : Image (input s) p x) (limit : p.toNat+331 < 2^64) : Entry s p x := by
  have size := a.bytes.fits
  have lo : 0x400000000 ≤ (AccountView.dataPtr p).toNat := a.above
  have length : x.data.length = (UInt64.ofNat x.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  exact ⟨a.info.above,limit,a.info.marker,a.info.address.bytes.data,
    OwnerAdmission.readLength a.info _ length⟩

theorem entries (tab : Table s p xs) : Entries s p xs := by
  induction xs generalizing p with
  | nil => trivial
  | cons x xs ih => exact ⟨entry tab.1 tab.2.1,ih tab.2.2⟩

theorem read (tab : Table s p xs) (idx : xs[n.toNat]? = some x) :
    ∃ addr, Input.skipAccounts p n s = .ok addr s ∧ Image (input s) addr x := by
  induction xs generalizing p n with
  | nil => simp at idx
  | cons y ys ih =>
    by_cases z : n = 0
    · subst n
      simp at idx
      subst x
      refine ⟨_,?_,tab.1⟩
      rw [Input.skipAccounts,dite_eq_left rfl]
      rfl
    · have pos : 0 < n.toNat := by
        rw [← UInt64.toNat_inj,UInt64.toNat_zero] at z
        omega
      have step : n.toNat = (n-1).toNat+1 := by
        rw [UInt64.toNat_sub_of_le n 1 (UInt64.le_iff_toNat_le.mpr pos),
          show (1:Ptr).toNat = 1 by rfl]
        omega
      rw [step,List.getElem?_cons_succ] at idx
      rw [CollectSearch.skip (t := s) (entry tab.1 tab.2.1) (fun _ _ => rfl) z]
      exact ih tab.2.2 idx

end Program.CollectTable
