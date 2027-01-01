import CancelMaskResult
import CancelPickResult
import CancelPosted

namespace Program.CancelPagePostImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedRule (offset)
open OrderRule (Active)
open CancelPickRule (index small)
open CancelPickRow (record)
open MakerInitRule (part)
variable {page : Raw} {id revision : Ptr} {expired : Bool}

def closed (page : Raw) (id revision : Ptr) (expired : Bool) :=
  CancelFinal.after (record page id) revision expired true

def marked (page : Raw) (id : Ptr) := CancelMaskResult.image page.data (id%16)

def after (page : Raw) (id revision : Ptr) (expired : Bool) :=
  let data := Wire.put (marked page id) (offset (index id)) (closed page id revision expired).data
  {page with data := data}

theorem separate (xs ys : Bytes) (i j n : Nat) (room : i+ys.length ≤ xs.length)
    (apart : j+n ≤ i ∨ i+ys.length ≤ j) :
    part (Wire.put xs i ys) j n = part xs j n := by
  have h := overwrite xs ys i room
  rcases apart with left|right
  · have prefixPart (a : Bytes) : part a j n = part (a.take i) j n := by
      simp only [part,List.drop_take,List.take_take,Nat.min_eq_left (by omega : n ≤ i-j)]
    rw [prefixPart,h.2.1,← prefixPart]
  · obtain ⟨k,rfl⟩ := Nat.exists_eq_add_of_le right
    simp only [part,← List.drop_drop,h.2.2.2]

theorem size (len : page.data.length = 6349) (id : Ptr) : (marked page id).length = 6349 := by
  unfold marked CancelMaskResult.image
  exact (overwrite _ _ _ (by rw [width,len];decide)).1.trans len

structure Layout (page dst : Raw) (id revision : Ptr) (expired : Bool) : Prop where
  length : dst.data.length = 6349
  header : dst.data.take 107 = page.data.take 107
  mask : Active dst = (PlaceMask.setLive (UInt16.ofNat (Active page)) (id%16) false).toNat
  bits : ∀ j, j < 16 → (Active dst).testBit j =
    if index id = j then false else (Active page).testBit j
  target : record dst id = closed page id revision expired
  siblings : ∀ j, j < 16 → index id ≠ j →
    PlacementSiblingRow.bytes dst j = PlacementSiblingRow.bytes page j

theorem layout (len : page.data.length = 6349)
    (changed : CancelFinal.Changed (record page id) (closed page id revision expired) revision expired) :
    Layout page (after page id revision expired) id revision expired := by
  let pos := offset (index id)
  let ys := (closed page id revision expired).data
  let value := PlaceMask.setLive (UInt16.ofNat (Active page)) (id%16) false
  have count : ys.length = 390 := changed.length
  have fit : pos+ys.length ≤ (marked page id).length := by
    have := small id
    rw [count,size len]
    unfold pos offset
    omega
  have start : 109 ≤ pos := Nat.le_add_right ..
  have spec := overwrite (marked page id) ys pos fit
  have enc : 107+(encode 2 value.toNat).length ≤ page.data.length := by rw [width,len];decide
  have mask : Active (after page id revision expired) = value.toNat := by
    change read (Wire.put (marked page id) pos ys) 107 2 = _
    rw [disjointPut _ _ _ _ _ fit (.inl start)]
    exact read_put page.data 107 2 value.toNat (by omega) value.toNat_lt
  refine ⟨spec.1.trans (size len id),?_,mask,?_,?_,?_⟩
  · exact (CancelFields.beforePut _ _ _ 107 fit (by omega)).trans (overwrite _ _ _ enc).2.1
  · intro j lt
    have bound : Active page < 2^16 := OwnerDelegate.readBound page.data 107 2
    rw [mask]
    unfold value
    rw [PlaceMask.bits _ _ _ (small id) _ lt,UInt16.toNat_ofNat',Nat.mod_eq_of_lt bound]
    rfl
  · have row := spec.2.2.1
    rw [count] at row
    change {page with data := ((Wire.put (marked page id) pos ys).drop pos).take 390} =
      {page with data := ys}
    rw [row]
  · intro j _ other
    change part (Wire.put (marked page id) pos ys) (offset j) 390 = _
    rw [separate _ _ _ _ _ fit (by rw [count];unfold pos offset;omega)]
    exact separate _ _ _ _ _ enc (.inr (by rw [width];unfold offset;omega))

end Program.CancelPagePostImage
