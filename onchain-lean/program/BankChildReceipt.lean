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

variable (h : BankTriple.Input s p a b d 8 r) (width : d.dataLen.toNat = 157)
    (room : 224 ≤ s.stackSp.toNat) (service : BankLinked.ChildService s p a b d 8 r)
    (tag : message s p [a,b,d] 8 = OwnerClose.tag)

include tag in
theorem childTag : triple ((message s p [a,b,d] 8).take 8) :=
  .inl (by rw [tag];rfl)

include h width room service tag

theorem decision :
    GovernProof.Success (OwnerWire.entry p s) ↔
      allowed r (owner s p a b d) (margin s p a b d) (target s p a b d) := by
  rw [BankWireTriple.decision (by decide) h (childTag tag)
    (BankOutcome.close h width room service tag),tag,← specification]
  exact exists_congr (fun _ => OwnerContract.close_iff ..)

theorem committed (ok : OwnerWire.entry p s = .ok () t) :
    BankTripleReceipt.Receipt s t p a b d 8 r [] ∧
    (∀ i, i < 3 → s.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) =
      t.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset)) ∧
    BankChildExit.Effect (margin s p a b d) (target s p a b d)
      (margin t p a b d) (target t p a b d) := by
  obtain ⟨es,receipt,rent⟩ := BankWireTriple.receipt (by decide) h (childTag tag)
    (BankOutcome.close h width room service tag) ok
  have host := receipt.host
  rw [tag,receipt.stable.owner] at host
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
    (mt (decision h width room service tag).mp no)
  have report := BankWireTriple.diagnostic (by decide) h (childTag tag)
    (BankOutcome.close h width room service tag) init err
  rw [tag] at report
  exact ⟨⟨_,_,err,report.2.1,visible⟩,code,u,err,report.1⟩

end Program.BankChildReceipt
