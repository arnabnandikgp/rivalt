import MakerEmit
import ObserveProject

namespace Program.MakerStore
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open StoreImage (Updated compose)
variable {s t : SvmState} {p : Ptr} {xs ys : Bytes}

def bytes (epoch next anchor slot time : Ptr) :=
  encode 8 epoch.toNat ++ encode 8 next.toNat ++ encode 8 anchor.toNat ++
    encode 8 slot.toNat ++ encode 8 time.toNat

def write (s : SvmState) (p epoch next anchor slot time : Ptr) :=
  let t := s.writeU64 (p+42) epoch
  let t := t.writeU64 (p+50) next
  let t := t.writeU64 (p+58) anchor
  let t := t.writeU64 (p+66) slot
  t.writeU64 (p+74) time

theorem append (h : Updated s t p (Wire.put xs 42 ys)) (j : Nat) (n : Ptr)
    (pos : 42 + ys.length = j) (room : j+8 ≤ xs.length) :
    Updated s (t.writeU64 (p+UInt64.ofNat j) n) p (Wire.put xs 42 (ys ++ encode 8 n.toNat)) := by
  have size := (overwrite xs ys 42 (by omega)).1
  have add := StoreImage.word h.data j n (by omega)
  rw [write64,ObserveProject.adjacent _ _ _ _ _ pos (by omega)] at add
  exact compose h add (size.trans
    (overwrite _ _ _ (by rw [List.length_append,width];omega)).1.symm)

theorem stored (im : BytesAt s p xs) (sz : 82 ≤ xs.length) (epoch next anchor slot time : Ptr) :
    Updated s (write s p epoch next anchor slot time) p
      (Wire.put xs 42 (bytes epoch next anchor slot time)) := by
  have h := StoreImage.word im 42 epoch (by omega)
  rw [write64] at h
  have h1 := append h 50 next (by simp [width]) (by omega)
  have h2 := append h1 58 anchor (by simp [width]) (by omega)
  have h3 := append h2 66 slot (by simp [width]) (by omega)
  exact append h3 74 time (by simp [width]) (by omega)

theorem payload (im : BytesAt t p (Wire.put xs 42 ys)) (sz : 82 ≤ xs.length) (len : ys.length = 40) :
    BytesAt t (p+42) ys := by
  have fits := im.fits
  have data := overwrite xs ys 42 (by omega)
  rw [data.1] at fits
  have eq : (p+42).toNat = p.toNat+42 := u64_add_ofNat_toNat_noWrap (k:=42) (by omega)
  refine ⟨by omega,?_⟩
  intro i hi
  rw [UInt64.add_assoc,show 42+UInt64.ofNat i = UInt64.ofNat (42+i) by rw [UInt64.ofNat_add];rfl,
    im.data _ (by rw [data.1];omega)]
  have entry := congrArg (fun l : Bytes => l[i]?) data.2.2.1
  rw [List.getElem?_take_of_lt hi,List.getElem?_drop,List.getElem?_eq_getElem hi,
    List.getElem?_eq_getElem (by rw [data.1];omega)] at entry
  exact Option.some.inj entry

end Program.MakerStore
