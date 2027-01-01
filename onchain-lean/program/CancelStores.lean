import CancelDenied
import FundChunk

namespace Program.CancelStores
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open RestingBalance (opened held readWord status)
open CancelFunds (active release)
open CollectSequence (bind refused)
variable {s t u : SvmState} {p expected total amount revision risk fee : Ptr}
    {row : Raw} {j : Nat} {expired : Bool}

open CancelFundsRead (Allowed fields)

open FundChunk (Chunk)
open CancelFunds (close)
variable {n : Nat} {xs ys : Bytes}

def state (s : SvmState) (q revision : Ptr) (expired : Bool) :=
  let a := s.writeU64 (q+8) (revision+1)
  let b := a.writeU64 (q+32) 0
  let c := b.writeU64 (q+40) 0
  let d := c.writeU64 (q+48) 0
  d.writeU8 (q+56) (if expired then 4 else 3)

def image (xs : Bytes) (j : Nat) (revision : Ptr) (expired : Bool) :=
  let a := write64 xs (j+8) (revision+1)
  let b := write64 a (j+32) 0
  let c := write64 b (j+40) 0
  let d := write64 c (j+48) 0
  Wire.put d (j+56) [if expired then 4 else 3]

theorem first (im : BytesAt s p xs) :
    Chunk s s p xs.length xs := ⟨rfl,⟨im,fun _ _ => rfl,rfl⟩,rfl⟩

theorem setWord (h : Chunk s t p n xs) (i : Nat) (v : Ptr) (room : i+8 ≤ n) :
    Chunk s (t.writeU64 (p+UInt64.ofNat i) v) p n (write64 xs i v) := by
  have bound : i+8 ≤ xs.length := by rw [h.len];exact room
  have len : (write64 xs i v).length = xs.length :=
    (overwrite xs (encode 8 v.toNat) i (by rw [width];exact bound)).1
  exact ⟨len.trans h.len,StoreImage.compose h.write (StoreImage.word h.write.data i v bound)
    len.symm,h.level⟩

theorem setByte (h : Chunk s t p n xs) (i : Nat) (v : UInt8) (room : i+1 ≤ n) :
    Chunk s (t.writeU8 (p+UInt64.ofNat i) v) p n (Wire.put xs i [v]) := by
  have bound : i+1 ≤ xs.length := by rw [h.len];exact room
  have len := (overwrite xs [v] i bound).1
  exact ⟨len.trans h.len,StoreImage.compose h.write (StoreImage.byte h.write.data i v bound)
    len.symm,h.level⟩

theorem run (s : SvmState) (p revision : Ptr) (expired : Bool) :
    close p revision expired s = .ok () (state s p revision expired) := rfl

theorem stored (im : BytesAt s p xs) (bound : j+57 ≤ xs.length) (revision : Ptr) (expired : Bool) :
    Chunk s (state s (atOffset p j) revision expired) p xs.length (image xs j revision expired) := by
  have a := setWord (first im) (j+8) (revision+1) (by omega)
  have b := setWord a (j+32) 0 (by omega)
  have c := setWord b (j+40) 0 (by omega)
  have d := setWord c (j+48) 0 (by omega)
  have e := setByte d (j+56) (if expired then 4 else 3) (by omega)
  simp only [state,PackedBytes.add]
  exact e

end Program.CancelStores
