import CreateIsoStore

namespace Program.CreateDomainGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage StoreImage

/-! The domain is restricted to id zero and an initialized mint with
six decimals and no freeze authority. Both checks follow the four calls. -/

abbrev allowed (mint : Raw) :=
  byte mint 44 = 6 ∧ byte mint 45 = 1 ∧ Wire.read mint.data 46 4 = 0

def check (m msg : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 m 44) == 6 && (← loadU8 m 45) == 1 && (← loadU32 m 46) == 0) 6003
  SolanaM.require ((← loadU16 msg 8) == 0) 6002

theorem step {s : SvmState} {m msg : Ptr} {mint : Raw} {id : UInt16}
    (im : BytesAt s m mint.data) (len : mint.data.length = 82)
    (data : BytesAt s (msg+8) (encode 2 id.toNat)) :
    check m msg s = if allowed mint then
      if id = 0 then .ok () s else .err 6002 s
      else .err 6003 s := by
  have decimals : s.readU8 (m+44) = byte mint 44 := AccountImage.asByte im 44 (by omega)
  have init : s.readU8 (m+45) = byte mint 45 := AccountImage.asByte im 45 (by omega)
  have opt : (s.readU32 (m+46)).toNat = Wire.read mint.data 46 4 := read32 im 46 (by omega)
  have key := OwnerRead.read16 data 0 (by rw [width];decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
    List.take_of_length_le (by rw [width];decide),roundTrip _ _ id.toNat_lt] at key
  have freeze : (s.readU32 (m+46) == 0) = true ↔ Wire.read mint.data 46 4 = 0 := by
    rw [beq_iff_eq,← UInt32.toNat_inj,opt,UInt32.toNat_zero]
  simp only [check,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU8,rawLoadU8,loadU16,rawLoadU16,
    decimals,init,SolanaM.require,Bool.and_eq_true,freeze,beq_iff_eq,and_assoc,allowed]
  by_cases good : byte mint 44 = 6 ∧ byte mint 45 = 1 ∧ Wire.read mint.data 46 4 = 0
  · rw [ite_eq_left good,ite_eq_left good]
    simp only [SolanaM.pure,UInt16.toNat_inj.mp key]
    by_cases zero : id = 0
    · rw [ite_eq_left zero,ite_eq_left zero];rfl
    · rw [ite_eq_right zero,ite_eq_right zero];rfl
  · rw [ite_eq_right good,ite_eq_right good];rfl

end Program.CreateDomainGate
