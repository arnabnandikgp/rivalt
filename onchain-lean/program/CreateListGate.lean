import CreateIsoStore

namespace Program.CreateListGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage

/-! Listing allocates both records before the domain counter and
cross flag checks. The next id must increase without wrapping. -/

def payload (id : UInt32) (cross : UInt8) : Bytes := encode 4 id.toNat ++ [cross]

abbrev valid (dom : Raw) (id : UInt32) (cross : UInt8) :=
  Wire.read dom.data 78 4 = id.toNat ∧ cross ≤ 1

def change (dom : Raw) (id : UInt32) : Raw :=
  {dom with data := Wire.put dom.data 78 (encode 4 (id.toNat+1))}

def update (p msg : Ptr) : SolanaM Unit := do
  let id ← loadU32 msg 8
  SolanaM.require (id == (← loadU32 p 78) && (← loadU8 msg 12) <= 1) 6007
  SolanaM.require (id != 0xffffffff) 6010
  storeU32 p 78 (id+1)

theorem step {s : SvmState} {p msg : Ptr} {dom : Raw} {id : UInt32} {cross : UInt8}
    (im : BytesAt s p dom.data) (len : dom.data.length = 82)
    (terms : BytesAt s (msg+8) (payload id cross)) :
    update p msg s = if valid dom id cross then
      if id.toNat + 1 < 2^32 then .ok () (s.writeU32 (p+78) (id+1)) else .err 6010 s
      else .err 6007 s := by
  have expected : (s.readU32 (p+78)).toNat = Wire.read dom.data 78 4 :=
    OwnerImage.read32 im 78 (by omega)
  have room : (payload id cross).length = 5 := by simp [payload,width]
  have code := OwnerImage.read32 terms 0 (by omega)
  have take : ((payload id cross).drop 0).take 4 = encode 4 id.toNat := rfl
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,take,roundTrip _ _ id.toNat_lt] at code
  have mode := terms.data 4 (by omega)
  rw [UInt64.add_assoc,show (8:Ptr)+UInt64.ofNat 4 = 12 by rfl] at mode
  have value : s.readU8 (msg+12) = cross := mode
  have ok : (id == s.readU32 (p+78)) = true ↔ Wire.read dom.data 78 4 = id.toNat := by
    rw [beq_iff_eq,← UInt32.toNat_inj,expected,eq_comm]
  have fit : (id != 0xffffffff) = true ↔ id.toNat + 1 < 2^32 := by
    rw [bne_iff_ne,Ne,← UInt32.toNat_inj,show (0xffffffff:UInt32).toNat = 4294967295 by rfl]
    have := id.toNat_lt
    omega
  simp only [update,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU8,rawLoadU8,value,
    UInt32.toNat_inj.mp code,SolanaM.require,Bool.and_eq_true,ok,decide_eq_true_eq,fit,valid]
  by_cases yes : Wire.read dom.data 78 4 = id.toNat ∧ cross ≤ 1
  · rw [ite_eq_left yes,ite_eq_left yes]
    by_cases room : id.toNat + 1 < 2^32
    · rw [ite_eq_left room,ite_eq_left room];rfl
    · rw [ite_eq_right room,ite_eq_right room];rfl
  · rw [ite_eq_right yes,ite_eq_right yes];rfl

theorem written {s : SvmState} {p : Ptr} {dom : Raw} {id : UInt32}
    (im : BytesAt s p dom.data) (len : dom.data.length = 82)
    (room : id.toNat + 1 < 2^32) :
    Updated s (s.writeU32 (p+78) (id+1)) p (change dom id).data ∧
      (change dom id).data.length = 82 ∧ Wire.read (change dom id).data 78 4 = id.toNat+1 := by
  have inc : (id+1).toNat = id.toNat+1 := by
    rw [UInt32.toNat_add,UInt32.toNat_one,Nat.mod_eq_of_lt room]
  have out := CreateGrantStore.word32 im 78 (id+1) (by omega)
  rw [inc] at out
  exact ⟨out,(overwrite _ (encode 4 (id.toNat+1)) 78 (by rw [width,len];decide)).1.trans len,
    read_put dom.data 78 4 _ (by omega) room⟩

end Program.CreateListGate
