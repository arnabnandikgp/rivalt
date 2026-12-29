import BankSendCanonical

namespace Program.BankSendOrder
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankWireMany BankSendShape OwnerAdmission
variable {xs : List SerializedAccSpec} (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len) (op : (message s p xs len).take 8 = tag)

def run (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  let o := signer p xs
  let m := acc p xs
  let d := OwnerThree.other p xs
  requireNonDup o
  requireSigner o
  Owner.transferCheck o m d (OwnerPair.program p xs len) len
  if xs.length > 3 then SolanaM.fail 6000
  else
    Owner.clear (OwnerEntry.parent p xs)
    let n ← loadU64 (OwnerPair.message p xs) 8
    Owner.move (OwnerEntry.parent p xs + 83) (OwnerThree.second p xs + 83) n
    Owner.bump (OwnerEntry.parent p xs) 101
    Owner.bump (OwnerThree.second p xs) 101
    Owner.emit m m d n 3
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
  have which : triple ((message s p xs len).take 8) := .inr (.inr (.inl op))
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

open BankWireFramework
variable {code : Ptr}

theorem parent (error : BankChildFramework.first s p xs len = some code) :
    OwnerWire.entry p s = .err code s := by
  unfold BankChildFramework.first at error
  split at error
  · cases error
    exact short wire size op ‹_›
  rw [route wire size op (by omega)]
  let x := signer p xs
  have dup : requireNonDup x Err.invalidAccountData s =
      SolanaM.require (s.mem x == ABI.nonDupMarker) Err.invalidAccountData s := rfl
  have sign : requireSigner x Err.missingRequiredSignature s =
      SolanaM.require (s.readU8 (x+ABI.accIsSignerOffset) != 0) Err.missingRequiredSignature s := rfl
  unfold firstError at error
  by_cases orig : s.mem (signer p xs) = ABI.nonDupMarker
  · have valid := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨orig,rfl⟩
    by_cases missing : s.readU8 (signer p xs+ABI.accIsSignerOffset) = 0
    · rw [ite_eq_right (fun ne => ne orig),ite_eq_left missing] at error
      cases error
      unfold x at sign
      simp only [run,Owner.transferCheck,Bind.bind,SolanaM.bind,valid,sign,missing,bne_self_eq_false]
      rfl
    have passed := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨missing,rfl⟩
    rw [ite_eq_right (fun ne => ne orig),ite_eq_right missing] at error
    have failed : OwnerEntry.marginHeader (signer p xs) (acc p xs) (OwnerPair.program p xs len) s =
        .err code s := by
      change OwnerWire.header _ _ _ _ = _
      rw [BankWireFramework.header,error]
    simp only [run,Owner.transferCheck,Bind.bind,SolanaM.bind,valid,passed,OwnerEntry.marginParts,failed]
  rw [ite_eq_left orig] at error
  cases error
  unfold x at dup
  simp only [run,Owner.transferCheck,Bind.bind,SolanaM.bind,dup,beq_eq_false_iff_ne.mpr orig]
  rfl

variable (count : 3 ≤ xs.length)
    (orig : s.mem (signer p xs) = ABI.nonDupMarker)
    (sign : s.readU8 (signer p xs+ABI.accIsSignerOffset) ≠ 0)
    (checked : Owner.requireMargin (signer p xs) (acc p xs) (OwnerPair.program p xs len) 6005 s = .ok () t)
include count orig sign checked

theorem receiver (problemAt : problem t (signer p xs) (OwnerThree.other p xs) (OwnerPair.program p xs len) = some code) :
    OwnerWire.entry p s = .err code t := by
  have valid := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨orig,rfl⟩
  have passed := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨sign,rfl⟩
  have failed : OwnerEntry.marginHeader (signer p xs) (OwnerThree.other p xs) (OwnerPair.program p xs len) t =
      .err code t := by
    change OwnerWire.header _ _ _ _ = _
    rw [BankWireFramework.header,problemAt]
  rw [route wire size op count]
  simp only [run,Owner.transferCheck,Bind.bind,SolanaM.bind,valid,passed,checked]
  simp only [OwnerEntry.marginParts,Bind.bind,SolanaM.bind,failed]

variable (dest : Owner.requireMargin (signer p xs) (OwnerThree.other p xs) (OwnerPair.program p xs len) 6008 t = .ok () u)
    (compatible : OwnerSend.check (acc p xs) (OwnerThree.other p xs) u = .ok () u)
include dest compatible

theorem rejected (reason : (¬ 16 ≤ len ∧ code = Err.invalidInstructionData) ∨
    (16 ≤ len ∧ 3 < xs.length ∧ code = 6000)) : OwnerWire.entry p s = .err code u := by
  have valid := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨orig,rfl⟩
  have passed := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨sign,rfl⟩
  have guarded : Owner.transferCheck (signer p xs) (acc p xs) (OwnerThree.other p xs)
      (OwnerPair.program p xs len) len s = SolanaM.require (len >= 16) Err.invalidInstructionData u := by
    have splitCheck : Owner.transferCheck (signer p xs) (acc p xs) (OwnerThree.other p xs)
        (OwnerPair.program p xs len) len = (do
        Owner.requireMargin (signer p xs) (acc p xs) (OwnerPair.program p xs len) 6005
        Owner.requireMargin (signer p xs) (OwnerThree.other p xs) (OwnerPair.program p xs len) 6008
        OwnerSend.check (acc p xs) (OwnerThree.other p xs)
        SolanaM.require (len >= 16) Err.invalidInstructionData : SolanaM Unit) := by
      simp only [Owner.transferCheck,OwnerSend.check,GovernRole.assoc]
    rw [splitCheck]
    simp only [Bind.bind,SolanaM.bind,checked,dest,compatible]
  rw [route wire size op count]
  simp only [run,Bind.bind,SolanaM.bind,valid,passed,guarded]
  rcases reason with ⟨bad,rfl⟩ | ⟨long,extra,rfl⟩
  · simp only [SolanaM.require,decide_eq_false bad];rfl
  simp only [SolanaM.require,decide_eq_true long,ite_true,SolanaM.pure,show xs.length > 3 from extra]
  rfl

end Program.BankSendOrder
