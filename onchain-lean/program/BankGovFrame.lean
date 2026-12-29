import BankGovReject

namespace Program.BankGovFrame
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankGovWire
variable {xs : List SerializedAccSpec} {e : Governance.Env}

theorem framed (h : BankObserved.Input s p xs len)
    (form : BankAdminForm.Framed xs.length len (message s p xs len)) :
    fault s p xs len = none := by
  have im := (BankLayout.instruction h.wire h.low).2.1
  unfold fault
  rcases form with ⟨num,wide,tag⟩|⟨num,wide,tag⟩|⟨num,wide,tag⟩|⟨num,wide,tag⟩
  · have size : 8 ≤ len := UInt64.le_trans (by decide : (8:UInt64) ≤ 16) wide
    rw [layout,num,(AccountImage.tagEq im (by rw [message,length];exact UInt64.le_iff_toNat_le.mp size)
      0x974bd1a862a2df24).mpr tag]
    change (if 8 ≤ len then
      if (4:UInt64) ≤ 4 then
        if 16 ≤ len then if (4:UInt64) = 4 then none else some 6000
        else some Err.invalidInstructionData
      else some Err.notEnoughAccountKeys
      else some Err.invalidInstructionData) = none
    simp only [size,wide,UInt64.le_refl,ite_true]
  · have size : 8 ≤ len := UInt64.le_trans (by decide : (8:UInt64) ≤ 17) wide
    rw [layout,num,(AccountImage.tagEq im (by rw [message,length];exact UInt64.le_iff_toNat_le.mp size)
      0xb69b8dc86b53af65).mpr tag]
    change (if 8 ≤ len then
      if (5:UInt64) ≤ 5 then
        if 17 ≤ len then if (5:UInt64) = 5 then none else some 6000
        else some Err.invalidInstructionData
      else some Err.notEnoughAccountKeys
      else some Err.invalidInstructionData) = none
    simp only [size,wide,UInt64.le_refl,ite_true]
  · have size : 8 ≤ len := UInt64.le_trans (by decide : (8:UInt64) ≤ 52) wide
    rw [layout,num,(AccountImage.tagEq im (by rw [message,length];exact UInt64.le_iff_toNat_le.mp size)
      0xfc05c976c8bdfceb).mpr tag]
    change (if 8 ≤ len then
      if (5:UInt64) ≤ 5 then
        if 52 ≤ len then if (5:UInt64) = 5 then none else some 6000
        else some Err.invalidInstructionData
      else some Err.notEnoughAccountKeys
      else some Err.invalidInstructionData) = none
    simp only [size,wide,UInt64.le_refl,ite_true]
  · have size : 8 ≤ len := UInt64.le_trans (by decide : (8:UInt64) ≤ 18) wide
    rw [layout,num,(AccountImage.tagEq im (by rw [message,length];exact UInt64.le_iff_toNat_le.mp size)
      0x9fc6950b7b1ffb52).mpr tag]
    change (if 8 ≤ len then
      if (6:UInt64) ≤ 6 then
        if 18 ≤ len then if (6:UInt64) = 6 then none else some 6000
        else some Err.invalidInstructionData
      else some Err.notEnoughAccountKeys
      else some Err.invalidInstructionData) = none
    simp only [size,wide,UInt64.le_refl,ite_true]

theorem pass (runtime : BankServices.RuntimeInput s p xs len e)
    (ok : Govern.entry p s = .ok () t) : fault s p xs len = none := by
  have shape := BankAdminBody.required runtime.serialized ok
  exact framed runtime.serialized (BankAdminResult.selected (BankAdminInput.input runtime shape) ok)

theorem success (runtime : BankServices.RuntimeInput s p xs len e) :
    GovernWire.entry p s = .ok () t ↔ Govern.entry p s = .ok () t := by
  rw [route runtime.serialized.wire]
  constructor
  · cases fault s p xs len with
    | none => exact fun h => h
    | some code =>
      obtain ⟨_,_,err,_⟩ := BankGovReject.failure s p xs len code
      simp only [err]
      intro impossible
      contradiction
  intro ok
  rw [pass runtime ok]
  exact ok

end Program.BankGovFrame
