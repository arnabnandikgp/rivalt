import FirmWriteRule

namespace Program.FirmSuffix
open Venue Wire
open FirmDecode FirmReplace
variable {x y : Bytes} {n : Nat}

theorem readEq (h : x.take n = y.take n) (i k : Nat) (ok : i+k ≤ n) :
    Wire.read x i k = Wire.read y i k := by
  have eq := congrArg (fun raw => Wire.read raw i k) h
  simp only [Wire.read,List.drop_take,List.take_take,Nat.min_eq_left (by omega : k ≤ n-i)] at eq
  exact eq

theorem sideEq (h : x.take n = y.take n) (i count : Nat) (ok : i+12*count ≤ n) :
    side x i count = side y i count := by
  unfold side
  apply List.map_congr_left
  intro j member
  have := List.mem_range.mp member
  unfold segment
  rw [readEq h _ 4 (by omega),readEq h (i+12*j+4) 4 (by omega),readEq h (i+12*j+8) 4 (by omega)]

theorem decoded (eq : x.take (size x) = y.take (size x)) :
    unpack y = unpack x ∧ size y = size x := by
  have read := readEq eq.symm
  have len : 27+12*(bids x+asks x) = size x := rfl
  have b : bids y = bids x := read 19 4 (by omega)
  have a : asks y = asks x := by
    unfold asks
    rw [b,read _ 4 (by omega)]
  refine ⟨?_,by rw [size,size,b,a]⟩
  unfold unpack
  rw [b,a,read 0 1 (by omega),read 1 2 (by omega),read 3 8 (by omega),read 11 8 (by omega),
    sideEq eq.symm 23 (bids x) (by omega),sideEq eq.symm (27+12*bids x) (asks x) (by omega)]

theorem stored {lo hi : Nat} (initial : size y ≤ y.length) (space : y.length = 1563)
    (ok : readBounds x = some (lo,hi)) :
    readBounds (payload y x) = some (lo,hi) ∧ unpack (payload y x) = unpack x := by
  have h := fit ok
  have p := sizePayload initial (by omega : size x ≤ y.length) h.1
  obtain ⟨decoded,sz⟩ := decoded p.2.1.symm
  rw [FirmDecode.decision,sz,p.1,decoded]
  exact ⟨⟨by omega,h.2.2.2⟩,rfl⟩

end Program.FirmSuffix
