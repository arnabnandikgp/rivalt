import PackedUse

namespace Program.PackedTarget
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PackedBytes (atOffset)
open PackedRule (offset)
open PackedUse (Used)
open PackedBlank (Zero)
open OrderRule (Active)
variable {s t : SvmState} {p i id out : Ptr} {live create : Bool} {page : Raw}

def Located (page : Raw) (i id : Ptr) :=
  (byte page 106).toNat < 2 ∧ i.toNat < 16 ∧ 64 ≤ id.toNat ∧
    id.toNat % 64 = (byte page 106).toNat*16+i.toNat

def Accepted (page : Raw) (i id : Ptr) (create : Bool) :=
  let j := i.toNat
  let live := (Active page).testBit j
  if word page (offset j) = 0 then
    live = false ∧ Zero page.data (offset j) 390 ∧ create = true
  else Used page j id live create

theorem empty (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (idx : i.toNat < 16) :
    (do SolanaM.require (!live) 6012
        PackedPick.blank (atOffset p (offset i.toNat)) 390
        SolanaM.require create 6025
        pure (0:Ptr)) s = .ok out t ↔
      (live = false ∧ Zero page.data (offset i.toNat) 390 ∧ create = true) ∧
      out = PackedChoice.result p page i.toNat create ∧ t = s := by
  have fit : offset i.toNat + (390:Ptr).toNat ≤ page.data.length := by
    rw [show (390:Ptr).toNat = 390 by rfl,offset];omega
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,Bool.not_eq_true',pure_ok_iff]
  constructor
  · rintro ⟨u,⟨no,a⟩,v,made,w,⟨fresh,c⟩,eq,z⟩
    subst u
    obtain ⟨all,b⟩ := (PackedBlank.blank im fit).mp made
    rw [fresh]
    exact ⟨⟨no,all,rfl⟩,eq,z.trans (c.trans b)⟩
  · rintro ⟨⟨no,all,fresh⟩,eq,z⟩
    rw [fresh] at eq
    exact ⟨s,⟨no,rfl⟩,s,(PackedBlank.blank im fit).mpr ⟨all,rfl⟩,s,⟨fresh,rfl⟩,eq,z⟩

theorem pick (im : BytesAt s p page.data) (len : page.data.length = 6349) :
    PackedPick.pick p i id create s = .ok out t ↔ Located page i id ∧
      Accepted page i id create ∧ out = PackedChoice.result p page i.toNat create ∧ t = s := by
  have num : loadU8 p 106 s = .ok (byte page 106) s := by
    have e : s.readU8 (p+106) = byte page 106 := AccountImage.asByte im 106 (by omega)
    rw [← e];rfl
  have mask : loadU16 p 107 s = .ok (s.readU16 (p+107)) s := rfl
  have bits : (s.readU16 (p+107)).toNat = Active page := OwnerRead.read16 im 107 (by omega)
  rw [PackedPick.pick,bind num]
  by_cases found : Located page i id
  · have idx := found.2.1
    have size : offset i.toNat+390 ≤ page.data.length := by unfold offset;omega
    have tag : loadU64 (atOffset p (offset i.toNat)) 0 s =
        .ok (word page (offset i.toNat)) s := by
      have v : s.readU64 (atOffset p (offset i.toNat)) = word page (offset i.toNat) :=
        OwnerRead.wordAt im _ (by omega)
      rw [← v,loadU64_ok_iff,UInt64.add_zero];exact ⟨rfl,rfl⟩
    have flag := (PackedUse.bound id i (byte page 106)).mpr found
    have yes : SolanaM.require true 6025 s = .ok () s := rfl
    rw [flag,bind yes,bind mask,PackedUse.liveBit _ _ idx,bits,PackedBytes.base,bind tag,
      and_iff_right found,Accepted]
    simp only [beq_iff_eq]
    split
    · exact empty im len idx
    · exact PackedUse.occupied im len idx
  · have flag := Bool.eq_false_iff.mpr (mt (PackedUse.bound id i (byte page 106)).mp found)
    rw [flag,iff_false_intro found,false_and]
    simp only [bind_ok_iff,require_ok_iff,Bool.false_eq_true,false_and,exists_false]

end Program.PackedTarget
