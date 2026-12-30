import PlaceWire
import RestingRows

namespace Program.PlaceShape
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PackedBytes (atOffset)
variable {s t : SvmState} {p : Ptr} {packed : Bool} {msg : Bytes}

def bit (msg : Bytes) (i : Nat) : UInt8 := msg[i]?.getD 0

def Flags (msg : Bytes) :=
  bit msg 8 ≤ 1 ∧ bit msg 9 ≤ 1 ∧ bit msg 10 ≤ 1 ∧ bit msg 67 ≤ 1

def rows (msg : Bytes) := Wire.read msg 140 4

def revision (msg : Bytes) := 144 + rows msg * 44

def selector (packed : Bool) : Bytes :=
  if packed then [30,166,144,82,174,227,180,65] else [24,75,157,141,55,235,179,13]

def Format (msg : Bytes) (packed : Bool) : Prop :=
  msg.take 8 = selector packed ∧ Flags msg ∧
  revision msg + (if packed then 16 else 8) ≤ msg.length

theorem fits (h : Format msg packed) : 152 ≤ msg.length := by
  obtain ⟨_,_,len⟩ := h
  unfold revision at len
  split at len <;> omega

theorem encoded (b : Bool) : encode 8 (PlaceWire.tag b).toNat = selector b := by
  cases b <;> decide

theorem byteAt (im : BytesAt s p msg) (i : Nat) (hi : i < msg.length) :
    s.readU8 (p+UInt64.ofNat i) = bit msg i := by
  rw [SvmState.readU8,im.data _ hi,bit,List.getElem?_eq_getElem hi]
  rfl

theorem flags (im : BytesAt s p msg) (width : 68 ≤ msg.length) :
    PlaceWire.flags p s = .ok () t ↔ Flags msg ∧ t = s := by
  have a : s.readU8 (p+8) = bit msg 8 := byteAt im 8 (by omega)
  have b : s.readU8 (p+9) = bit msg 9 := byteAt im 9 (by omega)
  have c : s.readU8 (p+10) = bit msg 10 := byteAt im 10 (by omega)
  have d : s.readU8 (p+67) = bit msg 67 := byteAt im 67 (by omega)
  simp only [PlaceWire.flags,bind_ok_iff,loadU8_ok_iff,require_ok_iff,
    Bool.and_eq_true,decide_eq_true_eq,Flags]
  constructor
  · rintro ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,⟨⟨⟨e,f⟩,g⟩,h⟩,rfl⟩
    exact ⟨⟨a ▸ e,b ▸ f,c ▸ g,d ▸ h⟩,rfl⟩
  · rintro ⟨⟨e,f,g,h⟩,rfl⟩
    refine ⟨_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,?_,rfl⟩
    rw [a,b,c,d]
    exact ⟨⟨⟨e,f⟩,g⟩,h⟩

theorem area (n : UInt32) (b : Bool) :
    ((if b then 160 else 152 : Ptr) + n.toUInt64*44).toNat =
      144+n.toNat*44+(if b then 16 else 8) := by
  have small := n.toNat_lt
  have eq : (n.toUInt64*44).toNat = n.toNat*44 := by
    rw [UInt64.toNat_mul,UInt32.toNat_toUInt64,show (44:Ptr).toNat = 44 by rfl]
    exact Nat.mod_eq_of_lt (by omega)
  cases b <;> simp only [Bool.false_eq_true,ite_false,ite_true,UInt64.toNat_add,eq,
    show (160:Ptr).toNat = 160 by rfl,show (152:Ptr).toNat = 152 by rfl] <;>
    rw [Nat.mod_eq_of_lt (by omega)] <;> omega

theorem locate (p : Ptr) (n : UInt32) :
    p + 144 + n.toUInt64*44 = atOffset p (144+n.toNat*44) := by
  rw [atOffset,UInt64.ofNat_add,UInt64.ofNat_mul,← UInt32.toNat_toUInt64,
    UInt64.ofNat_toNat,UInt64.add_assoc]
  rfl

end Program.PlaceShape
