import BankSendEffect

namespace Program.BankSendReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireMany BankWireSupport BankOutcome BankSendShape
open OwnerMove (amount)
variable {a b d : SerializedAccSpec} {r : Runtime}
  (size : 8 ≤ len) (h : BankTriple.Input s p a b d len r) (width : d.dataLen.toNat = 1698)
  (space : 240+208 < s.stackSp.toNat) (align : s.stackSp.toNat % 8 = 0)
  (service : BankLinked.MarginService s p a b d len r)
  (op : (message s p [a,b,d] len).take 8 = tag)
  (long : 16 ≤ len)

include h width space align service op long

theorem agreement :
    OwnerTriple.Agrees s p [a,b,d] r (clock s) (owner s p a b d) (margin s p a b d)
      (target s p a b d) (args (message s p [a,b,d] len)) :=
  OwnerSend.decisions (linked h width (by omega) service long op) (BankTriple.layout h space align)

include size
theorem decision :
    GovernProof.Success (OwnerWire.entry p s) ↔
      BankSendEffect.allowed r (owner s p a b d) (margin s p a b d) (target s p a b d)
        (amount (args (message s p [a,b,d] len))) := by
  rw [forwarded h.wire size (.inr (.inr (.inl op))) rfl,
    (agreement h width space align service op long).1,← BankSendEffect.specification (now := clock s)]
  apply exists_congr
  intro z
  have link := linked h width (by omega) service long op
  rw [← OwnerContract.dispatch_iff,OwnerContract.transfer_iff _ _ _ _ _ _ _ link.tag (OwnerSend.countBytes link)]

theorem committed (ok : OwnerWire.entry p s = .ok () t) :
    let data := args (message s p [a,b,d] len)
    (∃ e, BankTripleReceipt.Decoded data s t p a b d len r [e] ∧
      OwnerContract.Sent r (clock s) (owner s p a b d) (margin s p a b d) (target s p a b d)
        (amount data) ([owner s p a b d,margin t p a b d,target t p a b d],[e])) ∧
    (∀ i, i < 3 → s.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) =
      t.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset)) ∧
    BankSendEffect.Effect (margin s p a b d) (target s p a b d)
      (margin t p a b d) (target t p a b d) (amount data) := by
  rw [forwarded h.wire size (.inr (.inr (.inl op))) rfl] at ok
  obtain ⟨es,receipt⟩ := BankTripleReceipt.project h (agreement h width space align service op long) ok
  have host := receipt.host
  rw [receipt.stable.owner] at host
  have link := linked h width (by omega) service long op
  have rule := (OwnerContract.transfer_iff _ _ _ _ _ _ _ link.tag (OwnerSend.countBytes link)).mp host
  have ⟨_,_,_,_,_,_,_,_,_,_,_,_,images⟩ := rule
  have log := (Prod.mk.inj images).2
  subst es
  exact ⟨⟨_,receipt,rule⟩,BankWireTriple.rent h receipt.stable,BankSendEffect.effect rule⟩

theorem refusal (init : Send s p a b d r) (no : ¬ GovernProof.Success (OwnerWire.entry p s)) :
    Refused s p ∧ ∃ code u, OwnerWire.entry p s = .err code u ∧
      OwnerFault.first (OwnerFault.checks r (clock s) (args (message s p [a,b,d] len))
        [owner s p a b d,margin s p a b d,target s p a b d]) = some (.custom code.toNat) := by
  obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s) no
  have report := OwnerSend.receipt (linked h width (by omega) service long op) (BankTriple.layout h space align) init
  rw [← forwarded h.wire size (.inr (.inr (.inl op))) rfl,err] at report
  exact ⟨⟨_,_,err,report.2.2.2,visible⟩,code,u,err,report.1.symm⟩

end Program.BankSendReceipt
