import PlaceDecode

namespace Program.PlaceTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PackedBytes (atOffset)
variable {s t : SvmState} {p len out : Ptr} {packed : Bool} {msg : Bytes}
open PlaceShape (bit Format rows revision)

def word (msg : Bytes) (i : Nat) : UInt64 := UInt64.ofNat (Wire.read msg i 8)

def Policy (msg : Bytes) :=
  RestingSplit.Trigger (bit msg 19) (word msg 20) ∧
  RestingRows.Valid msg 144 (word msg 68) (bit msg 8 == 1) (rows msg)

theorem atWord (im : BytesAt s p msg) (i : Nat) (hi : i+8 ≤ msg.length) :
    s.readU64 (atOffset p i) = word msg i := by
  rw [word,← read64 im i hi,UInt64.ofNat_toNat];rfl

theorem commands (im : BytesAt s p msg) (fmt : Format msg packed) :
    PlaceWire.conditions p s = .ok () t ↔ Policy msg ∧ t = s := by
  have bound := PlaceShape.fits fmt
  have k : loadU8 p 19 s = .ok (bit msg 19) s := by
    rw [loadU8_ok_iff]
    have h : s.readU8 (p+19) = bit msg 19 := PlaceShape.byteAt im 19 (by omega)
    simp only [h,and_self]
  have a : loadU64 p 20 s = .ok (word msg 20) s := by
    rw [loadU64_ok_iff]
    have h : s.readU64 (p+20) = word msg 20 := atWord im 20 (by omega)
    simp only [h,and_self]
  have n : loadU32 p 140 s = .ok (s.readU32 (p+140)) s := rfl
  have b : loadU64 p 68 s = .ok (word msg 68) s := by
    rw [loadU64_ok_iff]
    have h : s.readU64 (p+68) = word msg 68 := atWord im 68 (by omega)
    simp only [h,and_self]
  have e : loadU8 p 8 s = .ok (bit msg 8) s := by
    rw [loadU8_ok_iff]
    have h : s.readU8 (p+8) = bit msg 8 := PlaceShape.byteAt im 8 (by omega)
    simp only [h,and_self]
  have count : (s.readU32 (p+140)).toNat = rows msg := read32 im 140 (by omega)
  rw [PlaceWire.conditions,bind k,bind a,Policy]
  apply RestingRows.first (fun _ => RestingSplit.triggerIff)
  rw [bind n,bind b,bind e]
  have len := fmt.2.2
  unfold revision at len
  have size : 144+(s.readU32 (p+140)).toUInt64.toNat*44 ≤ msg.length := by
    rw [UInt32.toNat_toUInt64,count];omega
  have ok := RestingRows.complete (t := t) (quantity := word msg 68)
    (exact := (bit msg 8 == 1)) im (fun _ => size)
  rw [UInt32.toNat_toUInt64,count] at ok
  exact ok

theorem both (im : BytesAt s p msg) (size : len.toNat = msg.length) :
    (PlaceWire.decode p len packed s = .ok out t ∧ PlaceWire.conditions p t = .ok () t) ↔
      Format msg packed ∧ Policy msg ∧ out = atOffset p (revision msg) ∧ t = s := by
  rw [PlaceDecode.complete im size]
  constructor
  · rintro ⟨⟨fmt,eq,rfl⟩,check⟩
    exact ⟨fmt,((commands im fmt).mp check).1,eq,rfl⟩
  · rintro ⟨fmt,ok,eq,rfl⟩
    exact ⟨⟨fmt,eq,rfl⟩,(commands im fmt).mpr ⟨ok,rfl⟩⟩

end Program.PlaceTerms
