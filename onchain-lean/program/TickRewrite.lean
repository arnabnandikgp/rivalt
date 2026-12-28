import TickReadback

namespace Program.TickRewrite
open Venue Wire CashWire TickCell TickPatch TickRevisit

/-! Replacing the last member of a cell clears then restores its bit.
The intermediate update disappears from the final page image. -/
variable {r : Raw} {loc : Venue.Tick.Location}

theorem twice (xs a b : Bytes) (i : Nat) (same : a.length = b.length)
    (room : i+a.length ≤ xs.length) : put (put xs i a) i b = put xs i b := by
  obtain ⟨_,head,_,tail⟩ := overwrite xs a i room
  rw [same] at tail
  rw [Wire.put,head,tail]
  rfl

theorem replace (size : r.data.length = 4393) (off : loc.offset < 64)
    (c d : Venue.Tick.Cell) :
    bitmap (Venue.Tick.writeCell r loc c) loc.offset d = bitmap r loc.offset d := by
  apply Nat.eq_of_testBit_eq
  intro j
  by_cases h : j < 64
  · rw [(bits _ d off).2 j h,(bits r d off).2 j h,mask size off,(bits r c off).2 j h]
    split <;> rfl
  · have power : 2^64 ≤ 2^j := Nat.pow_le_pow_right (by decide) (by omega)
    rw [Nat.testBit_lt_two_pow (Nat.lt_of_lt_of_le (bits _ d off).1 power),
      Nat.testBit_lt_two_pow (Nat.lt_of_lt_of_le (bits r d off).1 power)]

theorem repeatWrites (xs a b c d e f : Bytes) (i j k : Nat)
    (ab : i+a.length ≤ j) (bc : j+b.length ≤ k) (endAt : k+c.length ≤ xs.length)
    (ha : a.length = d.length) (hb : b.length = e.length) (hc : c.length = f.length) :
    put (put (put (put (put (put xs i a) j b) k c) i d) j e) k f =
      put (put (put xs i d) j e) k f := by
  have one := (overwrite xs a i (by omega)).1
  have two := (overwrite (put xs i a) b j (by omega)).1
  have four := (overwrite xs d i (by omega)).1
  have five := (overwrite (put xs i d) e j (by omega)).1
  rw [← OwnerDual.reversePut _ d c i k (by omega) (by omega),
    ← OwnerDual.reversePut _ d b i j (by omega) (by omega),twice _ _ _ _ ha (by omega),
    ← OwnerDual.reversePut _ e c j k (by omega) (by
      rw [(overwrite (put xs i d) b j (by omega)).1];omega),
    twice _ _ _ _ hb (by omega),twice _ _ _ _ hc (by omega)]

theorem same (size : r.data.length = 4393) (off : loc.offset < 64) (c d : Venue.Tick.Cell) :
    Venue.Tick.writeCell (Venue.Tick.writeCell r loc c) loc d = Venue.Tick.writeCell r loc d := by
  have eq := repeatWrites r.data (encode 8 (bitmap r loc.offset c)) (data c)
    (Cross.enc 8 c.whole) (encode 8 (bitmap (Venue.Tick.writeCell r loc c) loc.offset d))
    (data d) (Cross.enc 8 d.whole) 33 (41+60*loc.offset) (3881+8*loc.offset)
    (by rw [width];omega) (by rw [TickPatch.length];omega) (by rw [Cross.enc,width,size];omega)
    (by rw [width,width]) (by rw [TickPatch.length,TickPatch.length]) (by simp [Cross.enc,width])
  conv at eq => rhs; rw [replace size off]
  exact congrArg (fun bs : Bytes => ({r with data := bs} : Raw)) eq

end Program.TickRewrite
