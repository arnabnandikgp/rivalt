import PlaceCross

namespace Program.PlaceIsolated
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountImage (asKey asByte keyEq)
variable {s t : SvmState} {m x p r a out : Ptr} {ip record listing : Raw} {margin : Key}

def Bound (margin : Key) (ip record listing : Raw) :=
  key record 10 = ip.account.key ∧ key ip 10 = margin ∧ byte ip 8 = 7 ∧ byte ip 44 = 0 ∧
    Wire.read ip.data 53 4 = Wire.read listing.data 42 4 ∧
    (byte record 81 = 2 ↔ 0 < Wire.read ip.data 145 4)

theorem isolated (ma : AccountImage.KeyAt s m margin) (pos : AccountImage.KeyAt s x ip.account.key)
    (im : BytesAt s p ip.data) (len : ip.data.length = 157)
    (exe : BytesAt s r record.data) (rl : 124 ≤ record.data.length)
    (list : BytesAt s a listing.data) (ml : 83 ≤ listing.data.length) :
    PlacePosition.isolated m x p r a s = .ok out t ↔
      Bound margin ip record listing ∧ out = word ip 129 ∧ t = s := by
  have name : readPubkey s (r+10) = readPubkey s x ↔ key record 10 = ip.account.key :=
    keyEq (asKey exe 10 (by omega)) pos
  have link : readPubkey s (p+10) = readPubkey s m ↔ key ip 10 = margin :=
    keyEq (asKey im 10 (by omega)) ma
  have version : s.readU8 (p+8) = byte ip 8 := asByte im 8 (by omega)
  have closed : s.readU8 (p+44) = byte ip 44 := asByte im 44 (by omega)
  have idx : s.readU8 (r+81) = byte record 81 := asByte exe 81 (by omega)
  have market : (s.readU32 (p+53)).toNat = Wire.read ip.data 53 4 := read32 im 53 (by omega)
  have listed : (s.readU32 (a+42)).toNat = Wire.read listing.data 42 4 := read32 list 42 (by omega)
  have n : (s.readU32 (p+145)).toNat = Wire.read ip.data 145 4 := read32 im 145 (by omega)
  have gen : s.readU64 (p+129) = word ip 129 := OwnerRead.wordAt im 129 (by omega)
  have same : s.readU32 (p+53) = s.readU32 (a+42) ↔
      Wire.read ip.data 53 4 = Wire.read listing.data 42 4 := by
    rw [← UInt32.toNat_inj,market,listed]
  have count : ((s.readU8 (r+81) == 2) == (s.readU32 (p+145) != 0)) = true ↔
      (byte record 81 = 2 ↔ 0 < Wire.read ip.data 145 4) := by
    rw [idx,beq_iff_eq,Bool.eq_iff_iff,beq_iff_eq,bne_iff_ne,
      ne_eq,← UInt32.toNat_inj,n,UInt32.toNat_zero]
    exact iff_congr Iff.rfl (by omega)
  simp only [PlacePosition.isolated,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    loadU8_ok_iff,loadU32_ok_iff,loadU64_ok_iff,require_ok_iff,name]
  constructor
  · rintro ⟨_,⟨first,rfl⟩,_,⟨second,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,_,⟨rfl,rfl⟩,_,⟨h,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨valid,rfl⟩,eq,last⟩
    simp only [Bool.and_eq_true,beq_iff_eq,version,closed,same] at h
    exact ⟨⟨first,link.mp second,h.1.1,h.1.2,h.2,count.mp valid⟩,eq.trans gen,last⟩
  · rintro ⟨⟨first,second,v,c,k,valid⟩,eq,tail⟩
    refine ⟨_,⟨first,rfl⟩,_,⟨link.mpr second,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,_,⟨rfl,rfl⟩,_,⟨?_,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨count.mpr valid,rfl⟩,
      eq.trans gen.symm,tail⟩
    simp only [Bool.and_eq_true,beq_iff_eq,version,closed,same]
    exact ⟨⟨v,c⟩,k⟩

end Program.PlaceIsolated
