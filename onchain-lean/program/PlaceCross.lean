import PlaceVector

namespace Program.PlaceCross
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceIndex (start count)
open PlaceVector (Selected)
open CollectSequence (bind)
open AccountImage (asByte asKey keyEq)
variable {s t : SvmState} {p r a m i out : Ptr} {ma record listing : Raw}

def value (ma : Raw) (j : Nat) := if j = 16 then (1:Ptr) else word ma (start j+76)

def Bound (ma record listing : Raw) (gen : Ptr) :=
  key record 10 = ma.account.key ∧ byte record 81 = 0 ∧ byte listing 46 = 1 ∧
    ∃ j, Selected ma (Wire.read listing.data 42 4) j ∧ gen = value ma j

theorem selected (im : BytesAt s p ma.data) (len : ma.data.length = 1698)
    {wanted : Nat} (ok : Selected ma wanted i.toNat) :
    (if i = 16 then pure (1:Ptr) else loadU64 (p+154+i*96) 76) s = .ok out t ↔
    out = value ma i.toNat ∧ t = s := by
  have eq : i = 16 ↔ i.toNat = 16 := UInt64.toNat_inj.symm
  simp only [eq,value]
  split
  · exact pure_ok_iff ..
  · rename_i no
    have lt : i.toNat < 16 := by
      obtain ⟨le,(⟨same,_⟩|⟨lt,_⟩),_⟩ := ok <;> omega
    have field : s.readU64 (PackedBytes.atOffset p (start i.toNat)+76) =
        word ma (start i.toNat+76) := PackedBytes.eight im _ 76 (by
          change start i.toNat+76+8 ≤ _;unfold start;omega)
    rw [loadU64_ok_iff,PlaceIndex.address,field]

theorem cross (im : BytesAt s p ma.data) (len : ma.data.length = 1698)
    (actor : AccountImage.KeyAt s m ma.account.key)
    (exe : BytesAt s r record.data) (rl : 124 ≤ record.data.length)
    (list : BytesAt s a listing.data) (ml : 83 ≤ listing.data.length) :
    PlacePosition.cross m p r a s = .ok out t ↔ Bound ma record listing out ∧ t = s := by
  have link : readPubkey s (r+10) = readPubkey s m ↔ key record 10 = ma.account.key :=
    keyEq (asKey exe 10 (by omega)) actor
  have idx : s.readU8 (r+81) = byte record 81 := asByte exe 81 (by omega)
  have eligible : s.readU8 (a+46) = byte listing 46 := asByte list 46 (by omega)
  have market : (s.readU32 (a+42)).toUInt64.toNat = Wire.read listing.data 42 4 := by
    rw [UInt32.toNat_toUInt64];exact read32 list 42 (by omega)
  simp only [PlacePosition.cross,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,loadU8_ok_iff,
    loadU32_ok_iff,require_ok_iff,Bool.and_eq_true,beq_iff_eq,link]
  constructor
  · rintro ⟨_,⟨name,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨⟨free,yes⟩,rfl⟩,
      _,_,⟨rfl,rfl⟩,j,u,op,last⟩
    obtain ⟨ok,h⟩ := (PlaceVector.locate im len).mp op
    subst u
    rw [market] at ok
    obtain ⟨eq,same⟩ := (selected im len ok).mp last
    exact ⟨⟨name,idx ▸ free,eligible ▸ yes,_,ok,eq⟩,same⟩
  · rintro ⟨⟨name,free,yes,j,ok,eq⟩,same⟩
    have le : j ≤ 16 := by
      have n := ok.1
      rcases PlaceVector.selection ok with ⟨rfl,_⟩|⟨lt,_⟩ <;> omega
    let v := UInt64.ofNat j
    have casts : v.toNat = j := by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    rw [← casts] at ok eq
    refine ⟨_,⟨name,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨⟨idx.trans free,eligible.trans yes⟩,rfl⟩,
      _,_,⟨rfl,rfl⟩,v,s,(PlaceVector.locate im len).mpr ⟨?_,rfl⟩,?_⟩
    · rw [market];exact ok
    · exact (selected im len ok).mpr ⟨eq,same⟩

end Program.PlaceCross
