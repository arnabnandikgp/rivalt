import PlaceShape

namespace Program.PlaceDecode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PackedBytes (atOffset)
variable {s t : SvmState} {p len out : Ptr} {packed : Bool} {msg : Bytes}
open PlaceShape (Format rows revision)

theorem wide (im : BytesAt s p msg) (size : len.toNat = msg.length)
    (enough : (if packed then 160 else 152 : Ptr) ≤ len) :
    PlaceWire.decode p len packed s = .ok out t ↔
      Format msg packed ∧ out = atOffset p (revision msg) ∧ t = s := by
  have full : 152 ≤ msg.length := by
    have bound := UInt64.le_iff_toNat_le.mp enough
    split at bound <;> simp at bound <;> omega
  have tag := AccountImage.tagEq im (by omega) (PlaceWire.tag packed)
  rw [PlaceShape.encoded] at tag
  have count : (s.readU32 (p+140)).toNat = rows msg := read32 im 140 (by omega)
  have first : SolanaM.require (decide ((if packed then 160 else 152 : Ptr) ≤ len))
      Err.invalidInstructionData s = .ok () s := by
    rw [require_ok_iff];exact ⟨decide_eq_true enough,rfl⟩
  have next : loadU64 p 0 s = .ok (s.readU64 p) s := by
    rw [loadU64_ok_iff,UInt64.add_zero];exact ⟨rfl,rfl⟩
  have last : loadU32 p 140 s = .ok (s.readU32 (p+140)) s := rfl
  rw [PlaceWire.decode,bind first,bind next,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,
    beq_iff_eq,tag]
  have done :
      (do let n := (← loadU32 p 140).toUInt64
          SolanaM.require ((if packed then 160 else 152 : Ptr) + n*44 <= len)
            Err.invalidInstructionData
          pure (p+144+n*44)) s = .ok out t ↔
        revision msg + (if packed then 16 else 8) ≤ msg.length ∧
          out = atOffset p (revision msg) ∧ t = s := by
    rw [bind last,bind_ok_iff,OwnerContext.one]
    simp only [require_ok_iff,decide_eq_true_eq,
      UInt64.le_iff_toNat_le,PlaceShape.area,size,PlaceShape.locate,count,pure_ok_iff,revision]
    constructor
    · rintro ⟨_,⟨yes,rfl⟩,a,b⟩;exact ⟨yes,a,b⟩
    · rintro ⟨yes,rfl,rfl⟩;exact ⟨_,⟨yes,rfl⟩,rfl,rfl⟩
  constructor
  · rintro ⟨_,⟨ok,rfl⟩,h⟩
    rw [bind_ok_iff,OwnerContext.one] at h
    obtain ⟨u,bits,tail⟩ := h
    obtain ⟨valid,rfl⟩ := (PlaceShape.flags im (by omega)).mp bits
    obtain ⟨total,eq,same⟩ := done.mp tail
    exact ⟨⟨ok,valid,total⟩,eq,same⟩
  · rintro ⟨⟨ok,valid,total⟩,eq,same⟩
    refine ⟨s,⟨ok,rfl⟩,?_⟩
    rw [bind_ok_iff,OwnerContext.one]
    exact ⟨s,(PlaceShape.flags im (by omega)).mpr ⟨valid,rfl⟩,done.mpr ⟨total,eq,same⟩⟩

theorem complete (im : BytesAt s p msg) (size : len.toNat = msg.length) :
    PlaceWire.decode p len packed s = .ok out t ↔
      Format msg packed ∧ out = atOffset p (revision msg) ∧ t = s := by
  by_cases h : (if packed then 160 else 152 : Ptr) ≤ len
  · exact wide im size h
  have no : ¬ Format msg packed := by
    rintro ⟨_,_,bound⟩
    unfold revision at bound
    rw [UInt64.le_iff_toNat_le,size] at h
    cases packed <;> simp at h bound <;> omega
  simp only [PlaceWire.decode,bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,
    h,no,false_and,exists_false]

end Program.PlaceDecode
