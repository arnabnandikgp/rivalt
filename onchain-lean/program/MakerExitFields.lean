import MakerExitRule

namespace Program.MakerExitFields
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerExitRule (Free retire)
variable {r m rr mm : Raw}

structure Closed (r m rr mm : Raw) : Prop where
  free : Free m
  retired : byte rr 214 = 0
  disabled : byte mm 82 = 1
  epoch : (word rr 206).toNat = (word r 206).toNat+1
  revision : (word mm 101).toNat = (word m 101).toNat+1
  registration : rr.account = r.account ∧ rr.data.length = r.data.length
  margin : mm.account = m.account ∧ mm.data.length = m.data.length
  identity : ∀ i n, i+n ≤ 206 → Wire.read rr.data i n = Wire.read r.data i n
  stable : ∀ i n, (i+n ≤ 82 ∨ 83 ≤ i) → (i+n ≤ 101 ∨ 109 ≤ i) →
    Wire.read mm.data i n = Wire.read m.data i n
  dead : BankRetireReuse.Dead mm

theorem effect (registration : r.data.length = 215) (margin : m.data.length = 1698)
    (ok : retire r m = some (rr,mm)) : Closed r m rr mm := by
  obtain ⟨free,seq,epoch,inc,advance,rfl,rfl⟩ := MakerExitRule.decision.mp ok
  obtain ⟨len,flag,revision,frame⟩ := OwnerFrame.inactive m.data 82 101 seq (by omega) (by decide)
  have fit : 206+8 ≤ r.data.length := by omega
  have length := length64 r.data 206 epoch fit
  have last : 214+[(0:UInt8)].length ≤ (write64 r.data 206 epoch).length := by
    rw [length,registration];decide
  have written := overwrite (write64 r.data 206 epoch) [0] 214 last
  have dead : byte {m with data := put (write64 m.data 101 seq) 82 [1]} 82 = 1 := by
    simp only [byte,flag];rfl
  refine ⟨free,?_,dead,?_,?_,⟨rfl,written.1.trans length⟩,⟨rfl,len⟩,?_,frame,
    BankRetireReuse.disabled dead ?_⟩
  · have b : Wire.read (put (write64 r.data 206 epoch) 214 [0]) 214 1 = 0 :=
      congrArg Wire.decode written.2.2.1
    simp only [byte,b];rfl
  · simp only [word,disjointPut _ _ _ 206 8 last (.inl (by decide)),read_write64 _ _ _ fit,
      UInt64.ofNat_toNat]
    exact advance
  · simp only [word,revision,UInt64.ofNat_toNat]
    exact inc
  · intro i n hi
    exact (disjointPut _ _ _ i n last (.inl (by omega))).trans
      (disjoint64 _ _ _ fit i n (.inl hi))
  · intro env who
    simp [Venue.Owner.margin,dead]

theorem stale (h : Closed r m rr mm) :
    word r 206 ≠ word rr 206 ∧ word m 101 ≠ word mm 101 ∧ byte rr 214 ≠ 1 := by
  refine ⟨?_,?_,by rw [h.retired];decide⟩
  · intro eq
    have := h.epoch
    rw [eq] at this
    omega
  · intro eq
    have := h.revision
    rw [eq] at this
    omega

end Program.MakerExitFields
