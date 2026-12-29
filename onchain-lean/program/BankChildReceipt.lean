import BankChildExit

namespace Program.BankChildReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireSupport
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a b d : SerializedAccSpec} (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len)
open BankWireMany BankOutcome
variable {m c o : Raw}

def allowed (r : Runtime) (o m c : Raw) :=
  OwnerContract.Child r o m c ∧ word c 45 = 0 ∧ OwnerFrame.Unencumbered c.data 53 ∧
  0 < read m.data 99 2 ∧ (word c 129).toNat + 1 < 2^64 ∧ BankPolicy.room m

theorem specification : (∃ z, OwnerContract.Closed r o m c z) ↔ allowed r o m c := by
  rw [allowed,BankPolicy.revision]
  constructor
  · rintro ⟨_,auth,cash,empty,pos,g,q,gen,seq,_⟩
    exact ⟨auth,cash,(OwnerFrame.position _).mp empty,pos,gen ▸ g.toNat_lt,q,seq⟩
  rintro ⟨auth,cash,empty,pos,fit,q,seq⟩
  refine ⟨_,auth,cash,(OwnerFrame.position _).mpr empty,pos,UInt64.ofNat ((word c 129).toNat+1),
    q,?_,seq,rfl⟩
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]

variable (h : BankTriple.Input s p a b d len r) (width : d.dataLen.toNat = 157)
    (room : 224 ≤ s.stackSp.toNat) (service : BankLinked.ChildService s p a b d len r)
    (tag : (message s p [a,b,d] len).take 8 = OwnerClose.tag)

include tag in
theorem childTag : triple ((message s p [a,b,d] len).take 8) := .inl tag

include size tag in
theorem request : OwnerThree.Request (message s p [a,b,d] len) len OwnerCloseSpec.disc :=
  ⟨size,tag,by decide,by decide⟩

include tag in
theorem arguments :
    OwnerEnvelope.arguments [owner s p a b d,margin s p a b d,target s p a b d]
      (message s p [a,b,d] len) = OwnerClose.tag := by
  simp [OwnerEnvelope.arguments,tag,OwnerClose.tag]

include h width room service size tag

theorem agreement :
    OwnerTriple.Agrees s p [a,b,d] r (clock s) (owner s p a b d) (margin s p a b d)
      (target s p a b d) OwnerClose.tag :=
  OwnerCloseSpec.decisions (BankLinked.child h width room service) (request size tag) _

theorem decision :
    GovernProof.Success (OwnerWire.entry p s) ↔
      allowed r (owner s p a b d) (margin s p a b d) (target s p a b d) := by
  rw [forwarded h.wire size (childTag tag) rfl,(agreement size h width room service tag).1,
    ← specification]
  exact exists_congr (fun _ => (OwnerContract.dispatch_iff ..).symm.trans (OwnerContract.close_iff ..))

theorem committed (ok : OwnerWire.entry p s = .ok () t) :
    BankTripleReceipt.Decoded OwnerClose.tag s t p a b d len r [] ∧
    (∀ i, i < 3 → s.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) =
      t.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset)) ∧
    BankChildExit.Effect (margin s p a b d) (target s p a b d)
      (margin t p a b d) (target t p a b d) := by
  rw [forwarded h.wire size (childTag tag) rfl] at ok
  obtain ⟨es,receipt⟩ := BankTripleReceipt.project h (agreement size h width room service tag) ok
  have rent := BankWireTriple.rent h receipt.stable
  have host := receipt.host
  rw [receipt.stable.owner] at host
  have rule := (OwnerContract.close_iff ..).mp host
  obtain ⟨_,_,_,_,_,_,_,_,images⟩ := rule
  have log := (Prod.mk.inj images).2
  subst es
  exact ⟨receipt,rent,BankChildExit.effect ((OwnerContract.close_iff ..).mp host)⟩

theorem refusal (init : Child s p a b d r)
    (no : ¬ allowed r (owner s p a b d) (margin s p a b d) (target s p a b d)) :
    Refused s p ∧ ∃ code u, OwnerWire.entry p s = .err code u ∧
      OwnerFault.first (OwnerFault.checks r (clock s) OwnerClose.tag
        [owner s p a b d,margin s p a b d,target s p a b d]) = some (.custom code.toNat) := by
  obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s)
    (mt (decision size h width room service tag).mp no)
  have report := OwnerCloseSpec.receipt (BankLinked.child h width room service)
    (request size tag) init (clock s)
  rw [← forwarded h.wire size (childTag tag) rfl,err] at report
  exact ⟨⟨_,_,err,report.2.2.2,visible⟩,code,u,err,report.1.symm⟩

end Program.BankChildReceipt
