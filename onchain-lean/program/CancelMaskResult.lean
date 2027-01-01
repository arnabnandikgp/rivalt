import CancelMask
import PlaceMask
import OwnerDual

namespace Program.CancelMaskResult
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
variable {s t : SvmState} {page i : Ptr} {data : Bytes}

def mask (s : SvmState) (page i : Ptr) :=
  PlaceMask.setLive (s.readU16 (page+107)) i false

theorem run (s : SvmState) (page i : Ptr) :
    CancelMask.clear page i s = .ok () (s.writeU16 (page+107) (mask s page i)) := rfl

structure Effect (s t : SvmState) (page i : Ptr) : Prop where
  value : t.readU16 (page+107) = mask s page i
  cleared : (t.readU16 (page+107)).toNat.testBit i.toNat = false
  sibling : ∀ j : Nat, j < 16 → i.toNat ≠ j →
    (t.readU16 (page+107)).toNat.testBit j = (s.readU16 (page+107)).toNat.testBit j
  trace : traceOf t = traceOf s
  level : t.stackSp = s.stackSp
  keep : ∀ z : Ptr, z.toNat < page.toNat+107 ∨ page.toNat+109 ≤ z.toNat → t.mem z = s.mem z

theorem stored (room : page.toNat+109 ≤ 2^64) (small : i.toNat < 16)
    (ok : CancelMask.clear page i s = .ok () t) : Effect s t page i := by
  rw [run] at ok
  cases ok
  have atMask : (page+107).toNat = page.toNat+107 :=
    u64_add_ofNat_toNat_noWrap (k:=107) (by omega)
  refine ⟨readU16_writeU16_same ..,?_,?_,rfl,rfl,?_⟩
  · rw [readU16_writeU16_same,mask,PlaceMask.bits _ _ _ small _ small,ite_eq_left rfl]
  · intro j lt other
    rw [readU16_writeU16_same,mask,PlaceMask.bits _ _ _ small _ lt,ite_eq_right other]
  · intro z away
    exact MemBytes.writeU16_mem_outside _ _ _ _ (by omega) (by omega)

def image (data : Bytes) (i : Ptr) : Bytes :=
  let next := PlaceMask.setLive (UInt16.ofNat (read data 107 2)) i false
  Wire.put data 107 (encode 2 next.toNat)

theorem updated (im : BytesAt s page data) (wide : 109 ≤ data.length)
    (ok : CancelMask.clear page i s = .ok () t) :
    StoreImage.Updated s t page (image data i) := by
  rw [run] at ok
  cases ok
  have old : (s.readU16 (page+107)).toNat = read data 107 2 := OwnerRead.read16 im 107 wide
  rw [image,← old,UInt16.ofNat_toNat]
  exact OwnerDual.half im 107 (mask s page i) wide

end Program.CancelMaskResult
