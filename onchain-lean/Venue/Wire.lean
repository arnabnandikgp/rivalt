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

end Venue.Wire
