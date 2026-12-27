import Venue.Membership

/-! Decode the complete updated portfolio from its serialized representation. -/
namespace Venue.SlotWire
open Wire CashWire Venue.Membership RiskWire

def consistent (s : Slot) : Prop :=
  s.2.length = 96 ∧ (UInt32.ofNat (decode (s.2.take 4))).toNat = s.1

theorem freshBlock (id : UInt32) : consistent (fresh id) := by
  have ht (extra : Bytes) : (encode 4 id.toNat ++ extra).take 4 = encode 4 id.toNat := by
    simpa only [width] using (List.take_left (l₁ := encode 4 id.toNat) (l₂ := extra))
  simp only [consistent, fresh, List.length_append, List.length_replicate, width,
    List.append_assoc, ht, roundTrip 4 id.toNat id.toNat_lt, UInt32.ofNat_toNat]
  decide

theorem oldBlock (m : Raw) (size : m.data.length = 1698)
    (bound : read m.data 150 4 ≤ 16) : ∀ x ∈ slots m, consistent x := by
  intro x hx
  refine ⟨slotWidth m size bound x hx, ?_⟩
  simp only [slots, List.mem_map, List.mem_range] at hx
  obtain ⟨i,_,rfl⟩ := hx
  simp only [List.take_take,marketAt,Wire.read]
  rfl

theorem blockAt (ys : List Slot) (tail : Bytes) (valid : ∀ x ∈ ys, consistent x)
    (i : Nat) (hi : i < ys.length) :
    (((ys.map Prod.snd).flatten ++ tail).drop (96*i)).take 96 = ys[i].2 := by
  induction ys generalizing i with
  | nil => simp at hi
  | cons a ys ih =>
    have ha := (valid a (by simp)).1
    simp only [List.map_cons,List.flatten_cons,List.append_assoc]
    cases i with
    | zero =>
      simp only [Nat.mul_zero, List.drop_zero, List.getElem_cons_zero]
      rw [← ha,List.take_left]
    | succ i =>
      rw [show 96*(i+1) = a.2.length + 96*i by omega, ← List.drop_drop,
        List.drop_left, List.getElem_cons_succ]
      exact ih (fun x hx => valid x (by simp [hx])) i (by simpa using hi)

theorem bodySize (ys : List Slot) (valid : ∀ x ∈ ys, consistent x) :
    (ys.map Prod.snd).flatten.length = 96*ys.length := by
  have hp := packedSize ys (fun x h => (valid x h).1)
  simp only [pack,List.length_append,width] at hp
  omega

theorem unpack {post : Raw} {ys : List Slot} (bound : ys.length ≤ 16)
    (valid : ∀ x ∈ ys, consistent x)
    (written : (post.data.drop 150).take (12 + 96 * ys.length) = pack ys) :
    read post.data 150 4 = ys.length ∧ slots post = ys ∧ word post (154 + 96*ys.length) = 0 := by
  let t := (post.data.drop 150).drop (12 + 96 * ys.length)
  have layout : post.data.drop 150 =
      encode 4 ys.length ++ (ys.map Prod.snd).flatten ++ encode 8 0 ++ t := by
    rw [← List.take_append_drop (12 + 96 * ys.length) (post.data.drop 150), written]
    rfl
  rw [List.append_assoc, List.append_assoc] at layout
  have first (n x : Nat) (tail : Bytes) : (encode n x ++ tail).take n = encode n x := by
    simpa only [width] using (List.take_left (l₁ := encode n x) (l₂ := tail))
  have count : Wire.read post.data 150 4 = ys.length := by
    rw [Wire.read, layout, first]
    exact roundTrip _ _ (by omega)
  have body : post.data.drop 154 = (ys.map Prod.snd).flatten ++ (encode 8 0 ++ t) := by
    rw [show 154 = 150 + 4 by decide, ← List.drop_drop, layout]
    simpa only [width] using (List.drop_left (l₁ := encode 4 ys.length)
      (l₂ := (ys.map Prod.snd).flatten ++ (encode 8 0 ++ t)))
  refine ⟨count, ?_, ?_⟩
  · unfold slots
    rw [count]
    apply List.ext_getElem (by simp)
    intro i h hi
    rw [List.getElem_map, List.getElem_range]
    have cell : (post.data.drop (154 + 96*i)).take 96 = ys[i].2 := by
      rw [← List.drop_drop,body]
      exact blockAt ys _ valid i hi
    apply Prod.ext
    · change (UInt32.ofNat (Wire.read post.data (154 + 96*i) 4)).toNat = _
      rw [← (valid ys[i] (by simp)).2, ← cell, List.take_take]
      rfl
    · exact cell
  · rw [word, Wire.read, ← List.drop_drop, body, ← bodySize ys valid, List.drop_left,
      first, roundTrip _ _ (by decide)]
    rfl

theorem readback {m out : Raw} {id : UInt32} (size : m.data.length = 1698)
    (sorted : (slots m).Pairwise before) (h : update m id = some out) :
    (slots out).Perm (fresh id :: slots m) ∧ (slots out).Pairwise before ∧
    ((slots out).map Prod.fst).Nodup ∧ read out.data 150 4 ≤ 16 ∧
    word out (154 + 96 * read out.data 150 4) = 0 := by
  obtain ⟨_,_,_,_,_,ys,hp,hu,hs,hbound,hwrite,_⟩ := updateFrame size sorted h
  have len := hp.length_eq
  simp only [List.length_cons, slots, List.length_map, List.length_range] at len
  have valid : ∀ x ∈ ys, consistent x := by
    intro x hx
    rcases List.mem_cons.mp (hp.mem_iff.mp hx) with rfl|hx
    · exact freshBlock id
    · exact oldBlock m size (by omega) x hx
  obtain ⟨hc,hr,session⟩ := unpack hbound valid hwrite
  rw [hr,hc]
  exact ⟨hp,hs,hu,hbound,session⟩

end Venue.SlotWire
