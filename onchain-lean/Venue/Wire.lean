import Venue.CashAccounts

/-! Little-endian access for checked, fixed-width account projections. -/
namespace Venue.Wire

abbrev Bytes := List UInt8

def decode : Bytes → Nat
  | [] => 0
  | b :: rest => b.toNat + 256 * decode rest

def encode : Nat → Nat → Bytes
  | 0, _ => []
  | k + 1, x => UInt8.ofNat x :: encode k (x / 256)

theorem width (k x : Nat) : (encode k x).length = k := by
  induction k generalizing x <;> simp [encode, *]

theorem roundTrip (k x : Nat) (hx : x < 256 ^ k) : decode (encode k x) = x := by
  induction k generalizing x with
  | zero => simp [encode, decode] at *; omega
  | succ k ih =>
    rw [Nat.pow_succ] at hx
    simp only [encode, decode, UInt8.toNat_ofNat', ih (x / 256) (by omega)]
    omega

def read (data : Bytes) (offset size : Nat) : Nat :=
  decode ((data.drop offset).take size)

def put (data : Bytes) (offset : Nat) (value : Bytes) : Bytes :=
  data.take offset ++ value ++ data.drop (offset + value.length)

theorem overwrite (data value : Bytes) (i : Nat) (h : i + value.length ≤ data.length) :
    let out := put data i value
    out.length = data.length ∧ out.take i = data.take i ∧
    (out.drop i).take value.length = value ∧
    out.drop (i + value.length) = data.drop (i + value.length) := by
  have hi : i ≤ data.length := by omega
  have ht : (data.take i).length = i := by simp [Nat.min_eq_left hi]
  simp only [put, List.append_assoc]
  generalize he : data.take i = head at *
  rw [← ht]
  simp only [List.length_append, List.length_drop, List.take_left, List.drop_left]
  simp [← List.drop_drop]
  omega

def write64 (data : Bytes) (i : Nat) (x : UInt64) := put data i (encode 8 x.toNat)

theorem read_write64 (data : Bytes) (i : Nat) (x : UInt64) (h : i + 8 ≤ data.length) :
    read (write64 data i x) i 8 = x.toNat := by
  have hw := (overwrite data (encode 8 x.toNat) i (by rw [width]; exact h)).2.2.1
  rw [width] at hw
  unfold read write64
  rw [hw, roundTrip _ _ x.toNat_lt]

theorem length64 (data : Bytes) (i : Nat) (x : UInt64) (h : i + 8 ≤ data.length) :
    (write64 data i x).length = data.length :=
  (overwrite data (encode 8 x.toNat) i (by rw [width]; exact h)).1

theorem disjoint64 (data : Bytes) (i : Nat) (x : UInt64) (h : i + 8 ≤ data.length)
    (j n : Nat) (sep : j + n ≤ i ∨ i + 8 ≤ j) :
    read (write64 data i x) j n = read data j n := by
  have ho := overwrite data (encode 8 x.toNat) i (by rw [width]; exact h)
  have hp : (write64 data i x).take i = data.take i := ho.2.1
  have hs : (write64 data i x).drop (i+8) = data.drop (i+8) := by
    simpa only [width, write64] using ho.2.2.2
  rcases sep with hbefore | hafter
  · have part (xs : Bytes) : read xs j n = read (xs.take i) j n := by
      simp only [read, List.drop_take, List.take_take, Nat.min_eq_left (by omega : n ≤ i - j)]
    rw [part, hp, ← part]
  · obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le hafter
    simp only [read, ← List.drop_drop, hs]

theorem disjointPut (data v : Bytes) (i j n : Nat) (h : i + v.length ≤ data.length)
    (sep : j + n ≤ i ∨ i + v.length ≤ j) :
    read (put data i v) j n = read data j n := by
  have ho := overwrite data v i h
  rcases sep with hbefore | hafter
  · have part (xs : Bytes) : read xs j n = read (xs.take i) j n := by
      simp only [read, List.drop_take, List.take_take, Nat.min_eq_left (by omega : n ≤ i - j)]
    rw [part, ho.2.1, ← part]
  · obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le hafter
    simp only [read, ← List.drop_drop, ho.2.2.2]

theorem read_put (data : Bytes) (i k x : Nat) (h : i + k ≤ data.length)
    (widthOK : x < 256^k) :
    read (put data i (encode k x)) i k = x := by
  have hw := (overwrite data (encode k x) i (by rw [width]; exact h)).2.2.1
  rw [width] at hw
  rw [read, hw, roundTrip _ _ widthOK]

end Venue.Wire
