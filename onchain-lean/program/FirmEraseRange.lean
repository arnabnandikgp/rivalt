import FirmErase

namespace Program.FirmEraseRange
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FundChunk
variable {s t u : SvmState} {p q : Ptr} {i n a b : Nat}

open FirmErase
theorem chain {one two : SolanaM Unit} (room : p.toNat+12*n ≤ 2^64) (pos : 0 < a)
    (left : Clears p n i a one) (right : Clears p n (i+a) b two) :
    Clears p n i (a+b) (one >>= fun _ => two) := by
  intro s
  obtain ⟨t,ok,skip,active⟩ := left s
  obtain ⟨u,ok',skip',active'⟩ := right t
  refine ⟨u,by rw [MakerClock.bind ok,ok'],fun no => (skip' (by omega)).trans (skip no),?_⟩
  intro lt
  by_cases head : n ≤ i+a
  · rw [skip' head,show min (a+b) (n-i) = min a (n-i) by omega]
    exact active lt
  have first := active lt
  have second := active' (by omega)
  have index : (loc p i).toNat = p.toNat+12*i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [Nat.min_eq_left (by omega : a ≤ n-i)] at first
  rw [show 12*min (a+b) (n-i) = 12*a+12*min b (n-(i+a)) by omega]
  exact equal first second (by rw [loc,loc,Nat.mul_add,UInt64.ofNat_add,UInt64.add_assoc]) (by omega)

end Program.FirmEraseRange
