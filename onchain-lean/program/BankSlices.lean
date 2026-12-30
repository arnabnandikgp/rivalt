import BankObservationCodes

namespace Program.BankSlices
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankObservationRuntime BankBoundary
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {m st a b f r d : Raw} {i j n k : Nat}

theorem splitAt {x y : Bytes} (lx : x.length = n) (ly : y.length = k)
    (eq : field b i (n+k) = x ++ y) : field b i n = x ∧ field b (i+n) k = y := by
  constructor
  · have head := congrArg (List.take n) eq
    rw [List.take_left' lx,field,List.take_take,Nat.min_eq_left (by omega : n ≤ n+k)] at head
    exact head
  · have tail := congrArg (List.drop n) eq
    rw [List.drop_left' lx,field,List.drop_take,Nat.add_sub_cancel_left,List.drop_drop] at tail
    exact tail

theorem slice (same : field a i n = field f j n) (off k : Nat) (fit : off+k ≤ n) :
    field a (i+off) k = field f (j+off) k := by
  have cut (b : Raw) (i : Nat) :
      ((field b i n).drop off).take k = field b (i+off) k := by
    rw [field,List.drop_take,List.take_take,Nat.min_eq_left (by omega),List.drop_drop]
    rfl
  rw [← cut,← cut,same]

theorem signed (same : field a i n = field f j n) :
    RiskWire.signed a.data i n = RiskWire.signed f.data j n := by
  have eq : read a.data i n = read f.data j n := congrArg decode same
  simp only [RiskWire.signed,eq]

theorem clock (lo : 0 ≤ e.clock.time) (hi : e.clock.time < 2^63)
    (same : field a i 8 = encode 8 (e.clock.time % 2^64).toNat) :
    RiskWire.signed a.data i 8 = e.clock.time := by
  have eq : read a.data i 8 = e.clock.time.toNat := by
    change decode (field a i 8) = _
    rw [same,Int.emod_eq_of_lt lo (by omega),roundTrip _ _ (by omega)]
  rw [RiskWire.signed,eq]
  split <;> omega

end Program.BankSlices
