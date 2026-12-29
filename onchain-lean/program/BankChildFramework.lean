import BankChildSelect

namespace Program.BankChildFramework
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankChildSelect BankWireFramework OwnerAdmission
variable {xs : List SerializedAccSpec} {disc code : Ptr}
    (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len)
    (op : disc = OwnerCloseSpec.disc ∨ disc = OwnerMove.disc)
    (tag : (message s p xs len).take 8 = encode 8 disc.toNat)

def first (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  if xs.length < 3 then some Err.notEnoughAccountKeys
  else firstError s (signer p xs) (acc p xs) (OwnerPair.program p xs len)

def second (t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  let m := OwnerEntry.parent p xs
  if t.readU8 (m+78) == 0 && t.readU8 (m+79) == 0 then
    record t (acc p xs) (OwnerThree.other p xs) (OwnerPair.program p xs len) 157 0x3e53b672c047a967 10
  else some 6006

include wire size op tag

theorem parent (error : first s p xs len = some code) :
    OwnerWire.entry p s = .err code s := by
  unfold first at error
  split at error
  · cases error
    exact short wire size op tag ‹_›
  rw [route wire size op tag (by omega)]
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
      simp only [BankChildSelect.run,Bind.bind,SolanaM.bind,valid,sign,missing,bne_self_eq_false]
      rfl
    have passed := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨missing,rfl⟩
    rw [ite_eq_right (fun ne => ne orig),ite_eq_right missing] at error
    have failed : OwnerEntry.marginHeader (signer p xs) (acc p xs) (OwnerPair.program p xs len) s =
        .err code s := by
      change OwnerWire.header _ _ _ _ = _
      rw [BankWireFramework.header,error]
    simp only [BankChildSelect.run,Bind.bind,SolanaM.bind,valid,passed,OwnerEntry.marginParts,failed]
  rw [ite_eq_left orig] at error
  cases error
  unfold x at dup
  simp only [BankChildSelect.run,Bind.bind,SolanaM.bind,dup,beq_eq_false_iff_ne.mpr orig]
  rfl

variable (count : 3 ≤ xs.length)
    (orig : s.mem (signer p xs) = ABI.nonDupMarker)
    (sign : s.readU8 (signer p xs+ABI.accIsSignerOffset) ≠ 0)
    (checked : Owner.requireMargin (signer p xs) (acc p xs) (OwnerPair.program p xs len) 6006 s = .ok () t)
include count orig sign checked

theorem child (error : second t p xs len = some code) :
    OwnerWire.entry p s = .err code t := by
  have valid := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨orig,rfl⟩
  have passed := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨sign,rfl⟩
  rw [route wire size op tag count]
  have failed : Owner.requirePosition (acc p xs) (OwnerThree.other p xs) (OwnerPair.program p xs len) t =
      .err code t := by
    rw [OwnerPosition.parts]
    unfold second at error
    by_cases kind : (t.readU8 (OwnerEntry.parent p xs+78) == 0 && t.readU8 (OwnerEntry.parent p xs+79) == 0) = true
    · simp only [kind,ite_true] at error
      have ok : OwnerPosition.kind (acc p xs) t = .ok () t := by
        unfold OwnerEntry.parent at kind
        simp only [OwnerPosition.kind,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,kind]
        rfl
      simp only [Bind.bind,SolanaM.bind,ok,position,error]
    simp only [kind] at error
    cases error
    unfold OwnerEntry.parent at kind
    simp only [OwnerPosition.kind,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,SolanaM.require,kind]
    rfl
  simp only [BankChildSelect.run,Bind.bind,SolanaM.bind,valid,passed,checked,failed]

theorem extra (more : 3 < xs.length)
    (args : Owner.movementArgs (OwnerPair.message p xs) len disc u = .ok () u)
    (pos : Owner.requirePosition (acc p xs) (OwnerThree.other p xs)
      (OwnerPair.program p xs len) t = .ok () u) :
    OwnerWire.entry p s = .err 6000 u := by
  have valid := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨orig,rfl⟩
  have passed := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨sign,rfl⟩
  rw [route wire size op tag count]
  simp only [BankChildSelect.run,Bind.bind,SolanaM.bind,valid,passed,checked,pos,args,show xs.length > 3 from more,ite_true]
  rfl

end Program.BankChildFramework
