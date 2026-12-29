import BankSendOrder

namespace Program.BankAttachOrder
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankWireMany OwnerAdmission
abbrev tag := OwnerErrors.ix
abbrev disc := OwnerEntry.tag
variable {xs : List SerializedAccSpec} (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len) (op : (message s p xs len).take 8 = tag)

def run (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  let o := signer p xs
  let m := acc p xs
  let d := OwnerThree.other p xs
  requireNonDup o
  requireSigner o
  Owner.requireMargin o m (OwnerPair.program p xs len) 6006
  if xs.length > 3 then
    Owner.marketContext (AccountView.dataPtr m) d (OwnerPair.program p xs len)
    SolanaM.fail 6000
  else
    Owner.attach (AccountView.dataPtr m) d (OwnerPair.program p xs len)
    return ()

include wire size op
theorem short (few : xs.length < 3) : OwnerWire.entry p s = .err Err.notEnoughAccountKeys s := by
  by_cases small : xs.length < 2
  · exact BankWirePair.other wire small
  have count : xs.length = 2 := by omega
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,count]
    rfl
  have parse := wire.parse2_valid (by omega)
  have discEq := BankChildSelect.selector (disc := disc) wire size op
  simp only [OwnerWire.entry,Bind.bind,SolanaM.bind,num,BankWirePair.enough,
      show ¬ ((2:Ptr) > 2) by decide,ite_false,beq_self_eq_true,ite_true,parse,
      size,disc,loadU64,rawLoadU64,UInt64.add_zero,discEq] <;> rfl

theorem route (n : 3 ≤ xs.length) : OwnerWire.entry p s = run p len xs s := by
  have discEq := BankChildSelect.selector (disc := disc) wire size op
  have which : triple ((message s p xs len).take 8) := .inr (.inl op)
  by_cases three : xs.length = 3
  · rw [forwarded wire size which three]
    have num : Input.numAccounts p s = .ok 3 s := by
      simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,three]
      rfl
    have parse := wire.parse3_valid (by omega)
    have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
    have no : ¬xs.length > 3 := by omega
    simp only [Owner.entry,run,no,ite_false]
    simp only [Bind.bind,SolanaM.bind,num,show ((3 : UInt64) == 2) = false by decide,
      beq_self_eq_true,Bool.false_eq_true,ite_false,ok,parse,size,decide_eq_true,
      loadU64,rawLoadU64,UInt64.add_zero]
    have nd : requireNonDup (accPtr p xs 0) Err.invalidAccountData s =
        SolanaM.require (s.mem (accPtr p xs 0) == ABI.nonDupMarker) Err.invalidAccountData s := rfl
    have sig : requireSigner (accPtr p xs 0) Err.missingRequiredSignature s =
        SolanaM.require (s.readU8 (accPtr p xs 0+ABI.accIsSignerOffset) != 0) Err.missingRequiredSignature s := rfl
    by_cases orig : s.mem (accPtr p xs 0) = ABI.nonDupMarker
    · have first := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨orig,rfl⟩
      by_cases signed : s.readU8 (accPtr p xs 0+ABI.accIsSignerOffset) ≠ 0
      · have sign := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨signed,rfl⟩
        simp only [signer,first,sign,discEq]
        rfl
      simp only [signer,first,sig,Classical.byContradiction signed,bne_self_eq_false]
      rfl
    simp only [signer,nd,beq_eq_false_iff_ne.mpr orig]
    rfl
  have large : UInt64.ofNat xs.length > 3 := by
    rw [gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    change 3 < xs.length
    omega
  rw [BankWireMany.route wire size which (by omega),ite_eq_left large,discEq]
  simp only [run,show xs.length > 3 by omega,ite_true]
  rfl

end Program.BankAttachOrder
