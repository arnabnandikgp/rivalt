import BankMoveEffect

namespace Program.BankMoveReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireMany BankWireSupport BankOutcome BankMoveArgs
open OwnerMove (amount into)
variable {a b d : SerializedAccSpec} {r : Runtime}
  (size : 8 ≤ len) (h : BankTriple.Input s p a b d len r) (width : d.dataLen.toNat = 157)
  (space : 240+224 < s.stackSp.toNat) (align : s.stackSp.toNat % 8 = 0)
  (service : BankLinked.ChildService s p a b d len r)
  (op : (message s p [a,b,d] len).take 8 = tag)
  (wire : OwnerMove.WireForm (args (message s p [a,b,d] len)))

include size op in
theorem request : OwnerThree.Request (message s p [a,b,d] len) len OwnerMove.disc :=
  ⟨size,op,by decide,by decide⟩

include op in
theorem arguments :
    OwnerEnvelope.arguments [owner s p a b d,margin s p a b d,target s p a b d]
      (message s p [a,b,d] len) = args (message s p [a,b,d] len) := by
  simp [OwnerEnvelope.arguments,op,tag,args]

include wire in
theorem enough : 17 ≤ len := by
  have span := wire.length
  rw [args,List.length_take,message,length] at span
  apply UInt64.le_iff_toNat_le.mpr
  change 17 ≤ len.toNat
  exact span ▸ (show min 17 len.toNat ≤ len.toNat from Nat.min_le_right ..)

include size h width space align service op wire

theorem agreement :
    OwnerTriple.Agrees s p [a,b,d] r (clock s) (owner s p a b d) (margin s p a b d)
      (target s p a b d) (args (message s p [a,b,d] len)) :=
  OwnerMove.decisionsFor (BankLinked.child h width (by omega) service) (request size op)
    (enough wire) rfl wire (BankTriple.layout h space align)

theorem decision :
    GovernProof.Success (OwnerWire.entry p s) ↔
      BankMoveEffect.allowed r (owner s p a b d) (margin s p a b d) (target s p a b d)
        (amount (args (message s p [a,b,d] len))) (into (args (message s p [a,b,d] len))) := by
  rw [forwarded h.wire size (.inr (.inr (.inr op))) rfl,
    (agreement size h width space align service op wire).1,← BankMoveEffect.specification (now := clock s)]
  apply exists_congr
  intro z
  rw [← OwnerContract.dispatch_iff,OwnerContract.move_iff _ _ _ _ _ _ _ wire.tag wire.length,
    and_iff_right wire.direction]

theorem committed (ok : OwnerWire.entry p s = .ok () t) :
    let data := args (message s p [a,b,d] len)
    (∃ e, BankTripleReceipt.Decoded data s t p a b d len r [e] ∧
      OwnerContract.Moved r (clock s) (owner s p a b d) (margin s p a b d) (target s p a b d)
        (amount data) (into data) ([owner s p a b d,margin t p a b d,target t p a b d],[e])) ∧
    (∀ i, i < 3 → s.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) =
      t.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset)) ∧
    BankMoveEffect.Effect (margin s p a b d) (target s p a b d)
      (margin t p a b d) (target t p a b d) (amount data) (into data) := by
  rw [forwarded h.wire size (.inr (.inr (.inr op))) rfl] at ok
  obtain ⟨es,receipt⟩ := BankTripleReceipt.project h (agreement size h width space align service op wire) ok
  have host := receipt.host
  rw [receipt.stable.owner] at host
  have rule := ((OwnerContract.move_iff _ _ _ _ _ _ _ wire.tag wire.length).mp host).2
  have ⟨_,_,_,_,_,_,_,_,images⟩ := rule
  have log := (Prod.mk.inj images).2
  subst es
  exact ⟨⟨_,receipt,rule⟩,BankWireTriple.rent h receipt.stable,BankMoveEffect.effect rule⟩

theorem refusal (init : Child s p a b d r) (no : ¬ GovernProof.Success (OwnerWire.entry p s)) :
    Refused s p ∧ ∃ code u, OwnerWire.entry p s = .err code u ∧
      OwnerFault.first (OwnerFault.checks r (clock s) (args (message s p [a,b,d] len))
        [owner s p a b d,margin s p a b d,target s p a b d]) = some (.custom code.toNat) := by
  obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s) no
  have report := OwnerMove.receiptFor (BankLinked.child h width (by omega) service)
    (request size op) (enough wire) rfl wire (BankTriple.layout h space align) init
  rw [← forwarded h.wire size (.inr (.inr (.inr op))) rfl,err] at report
  exact ⟨⟨_,_,err,report.2.2.2,visible⟩,code,u,err,report.1.symm⟩

end Program.BankMoveReceipt
