import BankBoundary

namespace Program.BankBoundaryWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable ObserveProject
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key} {a b r f : Raw}
open BankBoundary

theorem stored (e : Env) (bs : b.data.length = 283) (rs : r.data.length = 243)
    (count : read b.data 63 4 ≤ 32) (keep : BankRefreshFields.Kept a r) :
    Stored e a r b (Observation.retain e r b) := by
  have t := sameDeadline keep
  let k := offset b
  let y := if e.clock.time ≤ deadline a then Wire.put b.data k (snapshot e r) else b.data
  let f := Observation.retain e r b
  have valid : 67 ≤ k ∧ k+88 ≤ 283 := by unfold k offset;omega
  have ls := snapshotSize rs e
  have lt := stampSize e
  have fit : k + (snapshot e r).length ≤ b.data.length := by omega
  have ly : y.length = 283 := by
    unfold y
    split
    · exact (overwrite _ _ _ fit).1.trans bs
    · exact bs
  have ft : k+72+(stamp e).length ≤ y.length := by omega
  have data : f.data = Wire.put y (k+72) (stamp e) := by
    change Wire.put (if e.clock.time ≤ deadline r then Wire.put b.data k (snapshot e r) else b.data)
      (k+72) (stamp e) = _
    rw [t]
  have before (i n : Nat) (sep : i+n ≤ k+72 ∨ k+88 ≤ i) :
      field f i n = (y.drop i).take n := by
    rw [field,data]
    exact outside _ _ _ _ ft (by omega)
  have unchanged (i n : Nat) (sep : i+n ≤ k ∨ k+88 ≤ i) : field f i n = field b i n := by
    rw [before i n (by omega)]
    unfold y
    split
    · exact outside _ _ _ _ fit (by omega)
    · rfl
  have pos : offset f = k :=
    congrArg (fun bytes => 67+4*decode bytes) (unchanged 63 4 (by omega))
  refine ⟨pos,by change 67 ≤ offset f ∧ offset f + 88 ≤ 283;rw [pos];exact valid,
    data ▸ ?_,unchanged,?_,?_,t⟩
  · exact (overwrite _ _ _ ft).1.trans ly
  · change field f (offset f+72) 16 = _
    rw [field,pos,data,← lt]
    exact (overwrite _ _ _ ft).2.2.1
  · change field f (offset f) 72 = _
    rw [pos,before k 72 (by omega)]
    unfold y
    split
    · rw [← ls]
      exact (overwrite _ _ _ fit).2.2.1
    · rfl

end Program.BankBoundaryWrite
