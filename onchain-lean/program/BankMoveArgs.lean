import BankChildFramework

namespace Program.BankMoveArgs
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankChildSelect OwnerAdmission
open scoped Classical
abbrev tag : Bytes := [32,128,119,131,82,186,232,187]
abbrev args (raw : Bytes) := raw.take 17

theorem decode {raw : Bytes} (im : BytesAt s p raw) (size : raw.length = len.toNat)
    (op : raw.take 8 = tag) :
    Owner.movementArgs p len OwnerMove.disc s =
      if _ : OwnerMove.WireForm (args raw) then .ok () s else .err Err.invalidInstructionData s := by
  have width : (args raw).length = min 17 len.toNat := by rw [args,List.length_take,size]
  have selected : (args raw).take 8 = tag := by rw [args,List.take_take];exact op
  have prefixBytes : BytesAt s p (args raw) := by
    refine ⟨by have := im.fits;omega,?_⟩
    intro i hi
    simp only [args,List.getElem_take]
    exact im.data i (by omega)
  split
  · rename_i wire
    have room : 17 ≤ len := by
      apply UInt64.le_iff_toNat_le.mpr
      change 17 ≤ len.toNat
      rw [← wire.length, width]
      exact Nat.min_le_right _ _
    exact OwnerMove.decoded prefixBytes room wire
  rename_i bad
  by_cases room : 17 ≤ len
  · have span : (args raw).length = 17 := width.trans (Nat.min_eq_left (UInt64.le_iff_toNat_le.mp room))
    have illegal : ¬ s.readU8 (p+16) ≤ 1 := by
      intro valid
      apply bad
      refine ⟨selected,span,?_⟩
      rw [← OwnerMove.field prefixBytes span]
      exact UInt8.le_iff_toNat_le.mp valid
    simp only [Owner.movementArgs,OwnerMove.disc,beq_self_eq_true,ite_true,SolanaM.require,
      Bind.bind,SolanaM.bind,decide_eq_true room,SolanaM.pure,loadU8,rawLoadU8,decide_eq_false illegal]
    rfl
  simp only [Owner.movementArgs,OwnerMove.disc,beq_self_eq_true,ite_true,SolanaM.require,
    Bind.bind,SolanaM.bind,decide_eq_false room]
  rfl

variable {xs : List SerializedAccSpec}
    (wire : ValidSerializedInput s p xs len)
    (room : 224 ≤ s.stackSp.toNat) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (size : 8 ≤ len) (op : (message s p xs len).take 8 = tag)

include wire room low op in
theorem afterChecks
    (ma : Owner.requireMargin (signer p xs) (acc p xs) (OwnerPair.program p xs len) 6006 s = .ok () t)
    (ip : Owner.requirePosition (acc p xs) (OwnerThree.other p xs) (OwnerPair.program p xs len) t = .ok () u) :
    Owner.movementArgs (OwnerPair.message p xs) len OwnerMove.disc u =
      if _ : OwnerMove.WireForm (args (message s p xs len)) then .ok () u else .err Err.invalidInstructionData u := by
  obtain ⟨base,bytes,_⟩ := BankLayout.instruction wire low
  have first := OwnerScratch.marginFrame _ _ _ _ _ (by omega) ((OwnerEntry.marginCheck ..).mp ma).2.1
  have level : t.stackSp.toNat + 104 = s.stackSp.toNat := by
    rw [first.sp,u64_sub_toNat_noWrap (by change 104 ≤ _; omega),show (104:UInt64).toNat = 104 by rfl]
    omega
  have second := (OwnerPosition.kept (by omega) (OwnerPosition.accepted _ _ _ _ _ ip).2).1
  exact decode (OwnerScratch.keepInput (OwnerScratch.keepInput bytes base first) (by omega) second)
    (BankWire.length ..) op

include wire room low size op in
theorem malformed (count : 3 ≤ xs.length)
    (orig : s.mem (signer p xs) = ABI.nonDupMarker)
    (sign : s.readU8 (signer p xs+ABI.accIsSignerOffset) ≠ 0)
    (ma : Owner.requireMargin (signer p xs) (acc p xs) (OwnerPair.program p xs len) 6006 s = .ok () t)
    (ip : Owner.requirePosition (acc p xs) (OwnerThree.other p xs) (OwnerPair.program p xs len) t = .ok () u)
    (bad : ¬ OwnerMove.WireForm (args (message s p xs len))) :
    OwnerWire.entry p s = .err Err.invalidInstructionData u := by
  have valid := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨orig,rfl⟩
  have passed := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨sign,rfl⟩
  rw [BankChildSelect.route wire size (.inr rfl) op count]
  have step := afterChecks wire room low op ma ip
  rw [dite_eq_right bad] at step
  simp only [BankChildSelect.run,Bind.bind,SolanaM.bind,valid,passed,ma,ip,step]

variable {a b d : SerializedAccSpec} {r : Runtime}
open BankWireSupport BankTriple BankOutcome

theorem resolved (h : BankChildShape.Context s p a b d len r)
    (service : BankTriple.Input s p a b d len r → d.dataLen.toNat = 157 → BankLinked.ChildService s p a b d len r)
    (n : 8 ≤ len) (selected : (message s p [a,b,d] len).take 8 = tag) :
    Refused s p ∨
      (BankTriple.Input s p a b d len r ∧ d.dataLen.toNat = 157 ∧ Child s p a b d r ∧
       OwnerMove.WireForm (args (message s p [a,b,d] len))) := by
  by_cases signed : s.mem (signer p [a,b,d]) = ABI.nonDupMarker ∧
      s.readU8 (signer p [a,b,d] + ABI.accIsSignerOffset) ≠ 0
  case neg =>
    left
    unfold Refused
    rw [BankWireMany.forwarded h.wire n (.inr (.inr (.inr selected))) rfl]
    exact BankCount.nonsigner h.wire rfl signed
  have valid := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨signed.1,rfl⟩
  have passed := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨signed.2,rfl⟩
  have path := BankChildSelect.route h.wire n (.inr rfl) selected (by simp)
  have quiet := BankChecks.margin (signer p [a,b,d]) (acc p [a,b,d]) (OwnerPair.program p [a,b,d] len) 6006 s
  cases ma : Owner.requireMargin (signer p [a,b,d]) (acc p [a,b,d]) (OwnerPair.program p [a,b,d] len) 6006 s with
  | err code v =>
    rw [ma] at quiet
    have err : OwnerWire.entry p s = .err code v := by
      rw [path]
      simp only [BankChildSelect.run,Bind.bind,SolanaM.bind,valid,passed,ma]
    exact .inl ⟨_,_,err,quiet,by rw [err];rfl⟩
  | ok val v =>
    cases val
    rw [ma] at quiet
    change traceOf v = traceOf s at quiet
    have pos := BankChildTrace.position (acc p [a,b,d]) (OwnerThree.other p [a,b,d]) (OwnerPair.program p [a,b,d] len) v
    cases ip : Owner.requirePosition (acc p [a,b,d]) (OwnerThree.other p [a,b,d]) (OwnerPair.program p [a,b,d] len) v with
    | err code w =>
      rw [ip] at pos
      have err : OwnerWire.entry p s = .err code w := by
        rw [path]
        simp only [BankChildSelect.run,Bind.bind,SolanaM.bind,valid,passed,ma,ip]
      exact .inl ⟨_,_,err,pos.trans quiet,by rw [err];rfl⟩
    | ok val w =>
      cases val
      by_cases good : OwnerMove.WireForm (args (message s p [a,b,d] len))
      · obtain ⟨input,width,_⟩ := BankChildShape.layout h ma ip signed.1
        have link := BankLinked.child input width h.space (service input width)
        exact .inr ⟨input,width,OwnerThree.initialized link (link.signed.mp signed.2) ma ip,good⟩
      rw [ip] at pos
      have err := malformed h.wire h.space h.below n selected (by simp) signed.1 signed.2 ma ip good
      exact .inl ⟨_,_,err,pos.trans quiet,by rw [err];rfl⟩

end Program.BankMoveArgs
