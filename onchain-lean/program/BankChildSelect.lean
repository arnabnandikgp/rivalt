import BankChildCanonical

namespace Program.BankChildSelect
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankWireMany OwnerAdmission
variable {xs : List SerializedAccSpec} {disc : Ptr}
    (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len)
    (op : disc = OwnerCloseSpec.disc ∨ disc = OwnerMove.disc)
    (tag : (message s p xs len).take 8 = encode 8 disc.toNat)

def run (p len disc : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  requireNonDup (signer p xs)
  requireSigner (signer p xs)
  Owner.requireMargin (signer p xs) (acc p xs) (OwnerPair.program p xs len) 6006
  Owner.requirePosition (acc p xs) (OwnerThree.other p xs) (OwnerPair.program p xs len)
  Owner.movementArgs (OwnerPair.message p xs) len disc
  if xs.length > 3 then SolanaM.fail 6000
  else
    Owner.clearLeg (OwnerThree.second p xs + 53)
    OwnerThree.run p len disc xs

include wire size tag in
theorem selector : s.readU64 (afterAccsPtr p xs+8) = disc := by
  have last : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    wire.accPtr_toNat (Nat.le_refl _)
  have limit := wire.noWrap
  have base : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have im : BytesAt s (OwnerPair.message p xs) (message s p xs len) := image (by omega)
  exact (AccountImage.tagEq im (by rw [message,length]; exact size) disc).mpr tag

include wire size op tag
theorem short (few : xs.length < 3) : OwnerWire.entry p s = .err Err.notEnoughAccountKeys s := by
  by_cases small : xs.length < 2
  · exact BankWirePair.other wire small
  have count : xs.length = 2 := by omega
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,count]
    rfl
  have parse := wire.parse2_valid (by omega)
  have discEq := selector wire size tag
  rcases op with rfl | rfl <;>
    simp only [OwnerWire.entry,Bind.bind,SolanaM.bind,num,BankWirePair.enough,
      show ¬ ((2:Ptr) > 2) by decide,ite_false,beq_self_eq_true,ite_true,parse,
      size,loadU64,rawLoadU64,UInt64.add_zero,discEq] <;> rfl

theorem route (n : 3 ≤ xs.length) : OwnerWire.entry p s = run p len disc xs s := by
  have discEq := selector wire size tag
  have which : triple ((message s p xs len).take 8) := by
    rw [tag]
    rcases op with rfl | rfl <;> unfold triple <;> decide
  by_cases three : xs.length = 3
  · rw [forwarded wire size which three]
    have num : Input.numAccounts p s = .ok 3 s := by
      simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq,three]
      rfl
    have parse := wire.parse3_valid (by omega)
    have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
    have no : ¬xs.length > 3 := by omega
    simp only [Owner.entry,run,OwnerThree.run,OwnerRoutes.retire,OwnerRoutes.isolated,
      GovernRole.assoc,no,ite_false]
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
        rcases op with rfl | rfl <;> rfl
      simp only [signer,first,sig,Classical.byContradiction signed,bne_self_eq_false]
      rfl
    simp only [signer,nd,beq_eq_false_iff_ne.mpr orig]
    rfl
  have large : UInt64.ofNat xs.length > 3 := by
    rw [gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]
    change 3 < xs.length
    omega
  have yes : (disc == 0xaa4ea730f1878f3b || disc == 0xbbe8ba5283778020) = true := by
    rcases op with rfl | rfl <;> decide
  rw [BankWireMany.route wire size which (by omega),ite_eq_left large,discEq,yes,ite_eq_left rfl]
  simp only [run,show xs.length > 3 by omega,ite_true]
  rfl

end Program.BankChildSelect
