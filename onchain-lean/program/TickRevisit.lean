import TickArrival

namespace Program.TickRevisit
open Venue Wire CashWire TickCell TickPatch

/-! A second lookup on the same page sees the updated occupancy word.
An untouched neighbor keeps its own bit, aggregate and whole cash. -/
variable {r : Raw} {loc : Venue.Tick.Location} {i j : Nat}

theorem bound (xs : Bytes) (i k : Nat) : read xs i k < 256^k := by
  have h := (Output.recover ((xs.drop i).take k)).1
  exact Nat.lt_of_lt_of_le h (Nat.pow_le_pow_right (by decide) (List.length_take_le ..))

theorem bits (r : Raw) (c : Venue.Tick.Cell) (off : i < 64) :
    bitmap r i c < 2^64 ∧ ∀ j, j < 64 → (bitmap r i c).testBit j =
      if i = j then decide (0 < c.count) else (read r.data 33 8).testBit j := by
  have top : read r.data 33 8 < 2^64 := bound _ _ 8
  have mask : 2^i < 2^64 := Nat.pow_lt_pow_right (by decide) off
  unfold bitmap
  split
  · next h =>
    refine ⟨Nat.and_lt_two_pow _ (Nat.lt_of_le_of_lt (Nat.sub_le _ (2^i)) (by decide : 2^64-1 < 2^64)),?_⟩
    intro j hj
    rw [Nat.testBit_and,show 2^64-1-2^i = 2^64-(2^i+1) by omega,
      Nat.testBit_two_pow_sub_succ mask,Nat.testBit_two_pow]
    by_cases eq : i = j <;> simp [eq,hj,beq_iff_eq.mp h]
  · next h =>
    refine ⟨Nat.or_lt_two_pow top mask,?_⟩
    intro j _
    have pos : 0 < c.count := Nat.pos_of_ne_zero (mt beq_iff_eq.mpr h)
    by_cases eq : i = j <;> simp [Nat.testBit_or,eq,pos]

def first (r : Raw) (loc : Venue.Tick.Location) (c : Venue.Tick.Cell) :=
  put r.data 33 (encode 8 (bitmap r loc.offset c))

def second (r : Raw) (loc : Venue.Tick.Location) (c : Venue.Tick.Cell) :=
  put (first r loc c) (41+60*loc.offset) (data c)

theorem sizes (size : r.data.length = 4393) (off : loc.offset < 64) (c : Venue.Tick.Cell) :
    (first r loc c).length = 4393 ∧ (second r loc c).length = 4393 ∧
      (Venue.Tick.writeCell r loc c).data.length = 4393 := by
  have one : (first r loc c).length = 4393 :=
    (overwrite _ (encode 8 _) 33 (by rw [width,size];decide)).1.trans size
  have two : (second r loc c).length = 4393 :=
    (overwrite _ (data c) (41+60*loc.offset) (by rw [TickPatch.length,one];omega)).1.trans one
  exact ⟨one,two,(overwrite (second r loc c) (Cross.enc 8 c.whole) (3881+8*loc.offset)
    (by rw [Cross.enc,width,two];omega)).1.trans two⟩

theorem mask (size : r.data.length = 4393) (off : loc.offset < 64) (c : Venue.Tick.Cell) :
    read (Venue.Tick.writeCell r loc c).data 33 8 = bitmap r loc.offset c := by
  obtain ⟨one,two,_⟩ := sizes size off c
  change read (put (second r loc c) _ (Cross.enc 8 c.whole)) 33 8 = _
  rw [disjointPut _ _ _ _ _ (by rw [Cross.enc,width,two];omega) (.inl (by omega)),second,
    disjointPut _ _ _ _ _ (by rw [TickPatch.length,one];omega) (.inl (by omega)),first,
    read_put _ _ _ _ (by omega) (bits r c off).1]

theorem neighbor (size : r.data.length = 4393) (off : loc.offset < 64) (other : j < 64)
    (ne : loc.offset ≠ j) (c : Venue.Tick.Cell) :
    entry (Venue.Tick.writeCell r loc c) j = entry r j ∧
    (occupied (Venue.Tick.writeCell r loc c) j ↔ occupied r j) := by
  obtain ⟨one,two,_⟩ := sizes size off c
  have keep (k n : Nat) (region : (41+60*j ≤ k ∧ k+n ≤ 41+60*j+60) ∨
      (3881+8*j ≤ k ∧ k+n ≤ 3881+8*j+8)) :
      read (Venue.Tick.writeCell r loc c).data k n = read r.data k n := by
    change read (put (second r loc c) _ (Cross.enc 8 c.whole)) k n = _
    rw [disjointPut _ _ _ _ _ (by rw [Cross.enc,width,two];omega) (by rw [Cross.enc,width];omega),
      second,disjointPut _ _ _ _ _ (by rw [TickPatch.length,one];omega) (by rw [TickPatch.length];omega),
      first,disjointPut _ _ _ _ _ (by rw [width,size];decide) (by rw [width];omega)]
  have eq : entry (Venue.Tick.writeCell r loc c) j = entry r j := by
    simp only [entry,RiskWire.signed,keep (41+60*j) 4 (by omega),keep (41+60*j+4) 8 (by omega),
      keep (41+60*j+12) 16 (by omega),keep (41+60*j+28) 16 (by omega),
      keep (41+60*j+44) 16 (by omega),keep (3881+8*j) 8 (by omega)]
  exact ⟨eq,by rw [occupied,occupied,eq,mask size off,(bits r c off).2 j other,ite_eq_right ne]⟩

end Program.TickRevisit
