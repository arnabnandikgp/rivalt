import CreateGrantStore
import OwnerClose

namespace Program.CreateIsoParent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage

/-! The child count is stored before the sequence is advanced.
A sequence refusal can therefore carry a tentative count increment. -/

def parent (a : Raw) (rev : UInt64) : Raw :=
  {a with data := Wire.put (write64 a.data 101 rev) 99 (encode 2 (Wire.read a.data 99 2 + 1))}

def advance (p : Ptr) : SolanaM Unit := do
  let children ← loadU16 p 99
  SolanaM.require (children != 65535) 6011
  storeU16 p 99 (children+1)
  Owner.bump p 101

def counted (s : SvmState) (p : Ptr) := s.writeU16 (p+99) (s.readU16 (p+99)+1)

theorem count {s : SvmState} {p : Ptr} {a : Raw} (im : BytesAt s p a.data)
    (size : a.data.length = 1698) (room : Wire.read a.data 99 2 + 1 < 65536) :
    let xs := Wire.put a.data 99 (encode 2 (Wire.read a.data 99 2 + 1))
    Updated s (counted s p) p xs ∧ xs.length = 1698 ∧
    (counted s p).readU64 (p+101) = word a 101 := by
  have val : (s.readU16 (p+99)).toNat = Wire.read a.data 99 2 :=
    OwnerRead.read16 im 99 (by omega)
  have inc : (s.readU16 (p+99)+1).toNat = Wire.read a.data 99 2 + 1 := by
    rw [UInt16.toNat_add,val,UInt16.toNat_one,Nat.mod_eq_of_lt room]
  have set := OwnerDual.half im 99 (s.readU16 (p+99)+1) (by omega)
  rw [inc] at set
  have fit : 99 + (encode 2 (Wire.read a.data 99 2 + 1)).length ≤ a.data.length := by rw [width];omega
  have len := (overwrite _ _ _ fit).1
  refine ⟨set,len.trans size,?_⟩
  exact UInt64.toNat_inj.mp ((OwnerImage.read64 set.data 101 (by omega)).trans
    ((disjointPut _ _ _ 101 8 fit (by rw [width];decide)).trans
      ((OwnerImage.read64 im 101 (by omega)).symm.trans
        (congrArg UInt64.toNat (OwnerRead.wordAt im 101 (by omega))))))

theorem result {s : SvmState} {p : Ptr} {a : Raw} (im : BytesAt s p a.data)
    (size : a.data.length = 1698) :
    advance p s =
      if Wire.read a.data 99 2 + 1 < 65536 then
        match Transfer.next (word a 101) with
        | none => .err 6010 (counted s p)
        | some n => .ok () ((counted s p).writeU64 (p+101) n)
      else .err 6011 s := by
  have val : (s.readU16 (p+99)).toNat = Wire.read a.data 99 2 :=
    OwnerRead.read16 im 99 (by omega)
  have ok : (s.readU16 (p+99) != 65535) = true ↔ Wire.read a.data 99 2 + 1 < 65536 := by
    rw [bne_iff_ne,Ne,← UInt16.toNat_inj,show (65535:UInt16).toNat = 65535 by rfl]
    have := (s.readU16 (p+99)).toNat_lt
    omega
  simp only [advance,Bind.bind,SolanaM.bind,loadU16,rawLoadU16,SolanaM.require,ok]
  by_cases good : Wire.read a.data 99 2 + 1 < 65536
  · rw [ite_eq_left good,ite_eq_left good]
    change Owner.bump p 101 (counted s p) = _
    rw [OwnerProof.bumpStep,(count im size good).2.2]
    cases Transfer.next (word a 101) <;> rfl
  · rw [ite_eq_right good,ite_eq_right good];rfl

theorem written {s : SvmState} {p : Ptr} {a : Raw} (im : BytesAt s p a.data)
    (size : a.data.length = 1698) (room : Wire.read a.data 99 2 + 1 < 65536) (n : UInt64) :
    Updated s ((counted s p).writeU64 (p+101) n) p (parent a n).data ∧
      (parent a n).data.length = 1698 := by
  obtain ⟨one,len,_⟩ := count im size room
  have step := StoreImage.word one.data 101 n (by omega)
  have eq := length64 _ 101 n (by rw [len];decide)
  have all := StoreImage.compose one step eq.symm
  unfold write64 at all eq
  rw [OwnerDual.reversePut _ _ _ 99 101 (by rw [width];decide) (by rw [width,size];decide)] at all eq
  exact ⟨all,eq.trans len⟩

end Program.CreateIsoParent
