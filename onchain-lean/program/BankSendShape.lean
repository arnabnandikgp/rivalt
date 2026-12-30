import BankMoveCanonical

namespace Program.BankSendShape
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple OwnerAdmission BankWireSupport BankOutcome
abbrev tag : Bytes := [165,37,22,127,153,115,111,40]
abbrev disc : Ptr := 0x286f73997f1625a5
abbrev args (raw : Bytes) := raw.take 16
variable {a b d : SerializedAccSpec} {r : Runtime}
  (h : BankChildShape.Context s p a b d len r)
  (size : 8 ≤ len) (op : (message s p [a,b,d] len).take 8 = tag)

theorem linked (input : BankTriple.Input s p a b d len r) (width : d.dataLen.toNat = 1698)
    (room : 208 ≤ s.stackSp.toNat) (service : BankLinked.MarginService s p a b d len r)
    (long : 16 ≤ len) (selected : (message s p [a,b,d] len).take 8 = tag) :
    OwnerSend.Linked s p [a,b,d] r (owner s p a b d) (margin s p a b d) (BankTriple.target s p a b d)
      (args (message s p [a,b,d] len)) len (message s p [a,b,d] len) :=
  ⟨view input,rfl,long,by rw [args,List.take_take];exact selected,(length ..).trans width,
    room,signerKey input,service⟩

include op in
theorem arguments :
    OwnerEnvelope.arguments [owner s p a b d,margin s p a b d,BankTriple.target s p a b d]
      (message s p [a,b,d] len) = args (message s p [a,b,d] len) := by
  simp [OwnerEnvelope.arguments,OwnerEnvelope.transfer,op,tag,args]

theorem short (o m dest ix pid : Ptr) (small : ¬ 16 ≤ len) :
    BankExtra.Denied (OwnerRoutes.send o m dest ix pid len) := by
  simp only [OwnerRoutes.send,Owner.transferCheck,GovernRole.assoc]
  apply BankExtra.thenDenied (BankChecks.margin _ _ _ _)
  intro
  apply BankExtra.thenDenied (BankChecks.margin _ _ _ _)
  intro
  apply BankExtra.thenDenied (BankWireThree.different _ _ _)
  intro
  apply BankExtra.thenDenied (BankTrace.key _ _ _)
  intro _ state
  simp only [Bind.bind,SolanaM.bind,SolanaM.require,decide_eq_false small,Bool.false_eq_true,ite_false]
  exact ⟨_,state,rfl,rfl⟩

include h size op in
theorem path (orig : s.mem (signer p [a,b,d]) = ABI.nonDupMarker)
    (sign : s.readU8 (signer p [a,b,d]+ABI.accIsSignerOffset) ≠ 0) :
    OwnerWire.entry p s =
      OwnerRoutes.send (signer p [a,b,d]) (acc p [a,b,d]) (OwnerThree.other p [a,b,d])
        (OwnerPair.message p [a,b,d]) (OwnerPair.program p [a,b,d] len) len s := by
  have selected := BankChildSelect.selector (disc := disc) h.wire size op
  rw [BankWireMany.forwarded h.wire size (.inr (.inr (.inl op))) rfl,
    OwnerRoutes.entry h.wire rfl orig sign size,selected]
  simp only [OwnerRoutes.select,disc,beq_self_eq_true,ite_true,Bind.bind,SolanaM.bind,
    signer,acc,OwnerThree.other,OwnerPair.message,OwnerPair.program]
  cases OwnerRoutes.send (accPtr p [a,b,d] 0) (accPtr p [a,b,d] 1) (accPtr p [a,b,d] 2)
    (afterAccsPtr p [a,b,d]+8) (afterAccsPtr p [a,b,d]+8+len) len s <;> rfl

include h size op
theorem resolved
    (service : BankTriple.Input s p a b d len r → d.dataLen.toNat = 1698 → BankLinked.MarginService s p a b d len r) :
    Refused s p ∨
      (BankTriple.Input s p a b d len r ∧ d.dataLen.toNat = 1698 ∧ Send s p a b d r ∧
       16 ≤ len ∧ a.isSigner ≠ 0 ∧ b.isWritable ≠ 0 ∧ d.isWritable ≠ 0) := by
  by_cases signed : s.mem (signer p [a,b,d]) = ABI.nonDupMarker ∧
      s.readU8 (signer p [a,b,d] + ABI.accIsSignerOffset) ≠ 0
  case neg =>
    left
    unfold Refused
    rw [BankWireMany.forwarded h.wire size (.inr (.inr (.inl op))) rfl]
    exact BankCount.nonsigner h.wire rfl signed
  have step := path h size op signed.1 signed.2
  by_cases long : 16 ≤ len
  case neg =>
    obtain ⟨_,_,err,quiet⟩ := short (signer p [a,b,d]) (acc p [a,b,d]) (OwnerThree.other p [a,b,d])
      (OwnerPair.message p [a,b,d]) (OwnerPair.program p [a,b,d] len) long s
    have fail := step.trans err
    exact .inl ⟨_,_,fail,quiet,by rw [fail];rfl⟩
  have quiet := BankChecks.margin (signer p [a,b,d]) (acc p [a,b,d]) (OwnerPair.program p [a,b,d] len) 6005 s
  cases ma : Owner.requireMargin (signer p [a,b,d]) (acc p [a,b,d]) (OwnerPair.program p [a,b,d] len) 6005 s with
  | err code v =>
    rw [ma] at quiet
    have err : OwnerWire.entry p s = .err code v := by
      rw [step]
      simp only [OwnerRoutes.send,Owner.transferCheck,Bind.bind,SolanaM.bind,ma]
    exact .inl ⟨_,_,err,quiet,by rw [err];rfl⟩
  | ok val v =>
    cases val
    rw [ma] at quiet
    change traceOf v = traceOf s at quiet
    have pos := BankChecks.margin (signer p [a,b,d]) (OwnerThree.other p [a,b,d]) (OwnerPair.program p [a,b,d] len) 6008 v
    cases dest : Owner.requireMargin (signer p [a,b,d]) (OwnerThree.other p [a,b,d])
        (OwnerPair.program p [a,b,d] len) 6008 v with
    | err code w =>
      rw [dest] at pos
      have err : OwnerWire.entry p s = .err code w := by
        rw [step]
        simp only [OwnerRoutes.send,Owner.transferCheck,Bind.bind,SolanaM.bind,ma,dest]
      exact .inl ⟨_,_,err,pos.trans quiet,by rw [err];rfl⟩
    | ok val w =>
      cases val
      obtain ⟨mark,flag,_,width,_⟩ := ((OwnerEntry.marginCheck ..).mp dest).1
      obtain ⟨input,span,writes⟩ := BankChildShape.records h ma mark flag width signed.1
      have link := linked input span (Nat.le_trans (by decide) h.space) (service input span) long op
      have sign := link.signed.mp signed.2
      have active := OwnerMargin.initialized link.first sign ma
      have next := OwnerMargin.initialized (OwnerSend.view link ((OwnerEntry.marginCheck ..).mp ma).2.1) sign dest
      have sa : ValidAccSlot s (accPtr p [a,b,d] 0) a := h.wire.slotsValid 0 (by simp)
      rw [ValidAccSlot,ite_eq_right (by simp [input.one])] at sa
      exact .inr ⟨input,span,⟨active,next⟩,long,fun z => signed.2 (sa.2.1.trans z),writes⟩

end Program.BankSendShape
