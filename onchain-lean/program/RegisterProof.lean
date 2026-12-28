import Register
import StoreImage
import Venue.Registry

namespace Program.RegisterProof
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage

/-! Directory allocation preserves every prior bit. Its one write is
exactly the host write, including paths with the high bit set. -/
theorem mask (path : UInt64) : (path &&& 63).toNat = path.toNat % 64 := by
  rw [UInt64.toNat_and]
  exact Nat.and_two_pow_sub_one_eq_mod _ 6

theorem bit (old path : UInt64) :
    old ||| (1 <<< (path &&& 63)) = UInt64.ofNat (Registry.addBit old.toNat path.toNat) := by
  have low := Nat.mod_lt path.toNat (by decide : 0 < 64)
  have small : 2^(path.toNat%64) < 2^64 := Nat.pow_lt_pow_right (by decide) low
  rw [← UInt64.toNat_inj,UInt64.toNat_or,UInt64.toNat_shiftLeft,mask,Nat.mod_eq_of_lt low,
    Nat.shiftLeft_eq,show (1:UInt64).toNat = 1 by rfl,Nat.one_mul,Nat.mod_eq_of_lt small,
    UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Registry.bounded _ _ old.toNat_lt)]
  rfl

theorem mark {s : SvmState} {p : Ptr} {a : Raw} (im : BytesAt s p a.data)
    (size : a.data.length = 34) (path : UInt64) :
    ∃ t, Register.mark p path s = .ok () t ∧
      StoreImage.Updated s t p (Registry.mark a path.toNat).data ∧
      ∀ i, (t.readU64 (p+26)).toNat.testBit i = true ↔
        (s.readU64 (p+26)).toNat.testBit i ∨ i = path.toNat%64 := by
  have old : s.readU64 (p+26) = word a 26 := OwnerRead.wordAt im 26 (by omega)
  have keep := StoreImage.word im 26
    (UInt64.ofNat (Registry.addBit (word a 26).toNat path.toNat)) (by omega)
  refine ⟨_,?_,keep,?_⟩
  · simp only [Register.mark,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,storeU64,rawStoreU64,
      old,bit]
    rfl
  · obtain ⟨_,len,bits⟩ := Registry.marked a path.toNat size
    have new := OwnerRead.wordAt (raw := Registry.mark a path.toNat) keep.data 26 (by omega)
    rw [old]
    exact new.symm ▸ bits

theorem parent (path : UInt64) :
    (path >>> 6).toNat = path.toNat / 64 := by
  rw [UInt64.toNat_shiftRight,Nat.shiftRight_eq_div_pow]
  rfl

theorem branch (p l : UInt8) (k x : UInt64) :
    (l < 10 && l+1 == p && (x >>> 6) == k && (p != 10 || x < 16)) = true ↔
      l.toNat < 10 ∧ p.toNat = l.toNat+1 ∧
      (∃ i, i < 64 ∧ x.toNat = k.toNat*64+i) ∧ (p.toNat = 10 → x.toNat < 16) := by
  rw [← Registry.branch_iff]
  simp only [Registry.branch,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,
    Bool.or_eq_true,bne_iff_ne,← UInt64.toNat_inj,parent,UInt8.lt_iff_toNat_lt,UInt64.lt_iff_toNat_lt,
    ← UInt8.toNat_inj,UInt8.toNat_add]
  rw [show (10:UInt8).toNat = 10 by rfl,show (1:UInt8).toNat = 1 by rfl,
    show (16:UInt64).toNat = 16 by rfl, show (p ≠ 10) ↔ p.toNat ≠ 10 from
      not_congr (show p = 10 ↔ p.toNat = 10 from UInt8.toNat_inj.symm)]
  omega

theorem page {s : SvmState} {p : Ptr} {a : Raw} (im : BytesAt s p a.data)
    (size : a.data.length = 34) (id : UInt64) :
    let path := id ^^^ 0x8000000000000000
    (path >>> 6).toNat = Registry.biased id.toNat / 64 ∧
    ∃ t, Register.mark p path s = .ok () t ∧
      StoreImage.Updated s t p (Registry.mark a (Registry.biased id.toNat)).data ∧
      ∀ i, (t.readU64 (p+26)).toNat.testBit i = true ↔
        (s.readU64 (p+26)).toNat.testBit i ∨ i = Registry.biased id.toNat%64 := by
  intro path
  have h : path.toNat = Registry.biased id.toNat := UInt64.toNat_xor _ _
  rw [parent,h,← h]
  exact ⟨rfl,mark im size path⟩

theorem shardCapacity (n : UInt16) :
    (0 < n && n <= 32 && (n &&& (n-1)) == 0) = true ↔
      [1,2,4,8,16,32].contains n.toNat := by
  by_cases cap : n ≤ 32
  · have all : ∀ i : Fin 33, let x := UInt16.ofNat i.val
        (0 < x && x <= 32 && (x &&& (x-1)) == 0) = true ↔
          [1,2,4,8,16,32].contains x.toNat := by decide
    have bound : n.toNat ≤ 32 := UInt16.le_iff_toNat_le.mp cap
    simpa only [UInt16.ofNat_toNat] using all ⟨n.toNat,by omega⟩
  · have bound : ¬ n.toNat ≤ 32 := fun h => cap (UInt16.le_iff_toNat_le.mpr h)
    simp [cap]
    omega

theorem shardRange (n h : UInt16)
    (accepted : (0 < n && n <= 32 && (n &&& (n-1)) == 0) = true) :
    (h &&& (n-1)).toNat = h.toNat &&& (n.toNat-1) ∧ (h &&& (n-1)).toNat < n.toNat := by
  have valid := (shardCapacity n).mp accepted
  simp only [Bool.and_eq_true,decide_eq_true_eq] at accepted
  have pos : 0 < n.toNat := UInt16.lt_iff_toNat_lt.mp accepted.1.1
  have upper : n.toNat ≤ 32 := UInt16.le_iff_toNat_le.mp accepted.1.2
  have sub : (n-1).toNat = n.toNat-1 := by
    rw [UInt16.toNat_sub,show (1:UInt16).toNat = 1 by rfl]
    omega
  rw [UInt16.toNat_and,sub]
  exact ⟨rfl,Registry.shardRange _ _ valid⟩

end Program.RegisterProof
