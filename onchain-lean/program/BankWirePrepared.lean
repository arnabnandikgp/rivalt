import BankWirePair

namespace Program.BankWirePrepared
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} {q width : Ptr} {o m : Raw} {data : Bytes}
    (wire : ValidSerializedInput s p [a,d] len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
open BankWirePair OwnerAdmission
variable (h : Context s p a d len r) (link : Invocation s p a d len r)
    (init : OwnerPair.Initialized r (first s p a d) (second s p a d))

include link init in
theorem prepared (width : Ptr) :
    ∃ t, OwnerPair.Ready s t p [a,d] (second s p a d) ((message s p [a,d] len).take width.toNat) ∧
      call p a d len width s =
        if Venue.Owner.margin r (first s p a d) (second s p a d) then
          if width != 0 then
            OwnerPair.select (OwnerEntry.parent p [a,d]) (OwnerPair.message p [a,d]) width t
          else .err Err.invalidInstructionData t
        else .err 6005 t := by
  have l := (inputs link).1
  obtain ⟨t,ready,_,step⟩ := OwnerMargin.prepared (OwnerPair.view l) init 6005
  have ix := OwnerScratch.keepInput (BankWirePair.take l.ix width.toNat) l.aboveIx ready.above
  have owner := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨l.owner,rfl⟩
  have sign := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr
    ⟨l.signed.mpr init.signed,rfl⟩
  refine ⟨t,⟨ready.margin,ix,ready.above,ready.trace,ready.level⟩,?_⟩
  change OwnerWire.pair (signer p [a,d]) (acc p [a,d]) (OwnerPair.program p [a,d] len)
    (OwnerPair.message p [a,d]) width s = _
  have matched := BankWireHeader.agrees (OwnerMargin.header (OwnerPair.view l) init)
  simp only [OwnerWire.pair,Bind.bind,SolanaM.bind,owner,sign,matched,step]
  cases Venue.Owner.margin r (first s p a d) (second s p a d) <;>
    simp only [SolanaM.require,Bool.false_eq_true,ite_false,ite_true]
  cases h : (width != 0) <;> rfl

theorem auth (ok : call p a d len width s = .ok () t) :
    s.mem (accPtr p [a,d] 0) = ABI.nonDupMarker ∧
    s.readU8 (accPtr p [a,d] 0+ABI.accIsSignerOffset) ≠ 0 ∧
    ∃ u, Owner.requireMargin (accPtr p [a,d] 0) (accPtr p [a,d] 1)
      (OwnerPair.program p [a,d] len) 6005 s = .ok () u := by
  unfold call OwnerWire.pair at ok
  obtain ⟨⟨⟩,u,orig,rest⟩ := (bind_ok_iff ..).mp ok
  obtain ⟨marker,rfl⟩ := (requireNonDup_ok_iff ..).mp orig
  obtain ⟨⟨⟩,v,sign,more⟩ := (bind_ok_iff ..).mp rest
  obtain ⟨signed,rfl⟩ := (requireSigner_ok_iff ..).mp sign
  obtain ⟨⟨⟩,w,checked,_⟩ := (bind_ok_iff ..).mp more
  exact ⟨marker,signed,w,BankWireHeader.accepts.mp checked⟩

include h in
theorem required (ok : call p a d len width s = .ok () t) :
    Invocation s p a d len r ∧ OwnerPair.Initialized r (first s p a d) (second s p a d) := by
  obtain ⟨marker,sign,_,active⟩ := auth ok
  have one : ValidAccSlot s (accPtr p [a,d] 0) a := h.wire.slotsValid 0 (by simp)
  have two : ValidAccSlot s (accPtr p [a,d] 1) d := h.wire.slotsValid 1 (by simp)
  have owner := BankShape.original one marker
  obtain ⟨auth,_,_⟩ := (OwnerEntry.marginCheck ..).mp active
  obtain ⟨unique,_,_,size,_⟩ := auth
  have margin := BankShape.original two unique
  rw [ValidAccSlot,ite_eq_right (by simp [margin])] at two
  have eq := two.2.2.2.2.2.2.2.1.symm.trans size
  have l := invocation h owner margin (by rw [eq];rfl)
  have image := (inputs l).1
  exact ⟨l,OwnerMargin.initialized (OwnerPair.view image) (image.signed.mp sign) active⟩

end Program.BankWirePrepared
