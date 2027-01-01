import FirmCached
import FirmEnroll

namespace Program.FirmDecode
open Venue Wire
open FirmSurface FirmInterval

def bids (t : Bytes) := Wire.read t 19 4
def asks (t : Bytes) := Wire.read t (23+12*bids t) 4
def size (t : Bytes) := 27+12*(bids t+asks t)

def segment (t : Bytes) (i : Nat) : Segment :=
  ⟨Wire.read t i 4,Wire.read t (i+4) 4,Wire.read t (i+8) 4⟩

def side (t : Bytes) (start n : Nat) :=
  (List.range n).map (fun i => segment t (start+12*i))

def unpack (t : Bytes) : Terms :=
  ⟨Wire.read t 0 1,Wire.read t 1 2,Wire.read t 3 8,Wire.read t 11 8,
    side t 23 (bids t),side t (27+12*bids t) (asks t)⟩

def readBounds (t : Bytes) : Option (Nat × Nat) := do
  guard (size t ≤ t.length && bids t ≤ 64 && asks t ≤ 64)
  bounds (unpack t)

theorem lengths (t : Bytes) :
    (unpack t).bids.length = bids t ∧ (unpack t).asks.length = asks t := by
  simp [unpack,side]

theorem fit {t : Bytes} {lo hi : Nat} (pass : readBounds t = some (lo,hi)) :
    size t ≤ t.length ∧ 27 ≤ size t ∧ size t ≤ 1563 ∧ bounds (unpack t) = some (lo,hi) := by
  simp only [readBounds,guard,Bool.and_eq_true,decide_eq_true_eq] at pass
  split at pass
  · refine ⟨?_,?_,?_,pass⟩ <;> unfold size at * <;> omega
  contradiction

theorem decision {t : Bytes} {lo hi : Nat} : readBounds t = some (lo,hi) ↔
    size t ≤ t.length ∧ bounds (unpack t) = some (lo,hi) := by
  constructor
  · intro ok; exact ⟨(fit ok).1,(fit ok).2.2.2⟩
  · rintro ⟨length,ok⟩
    have hh := (parts ok).1
    simp only [header,Bool.and_eq_true,decide_eq_true_eq,(lengths t).1,(lengths t).2] at hh
    simp [readBounds,guard,length,hh.1.2,hh.2,ok]

/-- Bound both intermediate reads made while locating the two vectors. -/
theorem lengthsFit {t : Bytes} (ok : size t ≤ t.length) :
    19+4 ≤ t.length ∧ 23+12*bids t+4 ≤ t.length ∧
    (∀ i, i < bids t → 23+12*i+12 ≤ size t) ∧
    (∀ i, i < asks t → 27+12*bids t+12*i+12 ≤ size t) := by
  unfold size at *
  constructor
  · omega
  refine ⟨by omega,fun i hi => by omega,fun i hi => by omega⟩

end Program.FirmDecode
