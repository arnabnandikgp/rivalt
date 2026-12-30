import BankRegBank

namespace Program.BankRegDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
open BankRegTree BankRegAuth GovernInput BankSetupSpace BankSetupRegion RegisterTree
variable {kind : Kind} {n : Ptr} {used : Nat} {b : UInt8} {w : SvmState}
open BankRegScratch BankRegRead
variable {keys : Nat → Key}
open BankRegBank BankSetupLedger

/- This is a predicate of the signed input and external service values.
It does not ask for a successful guard, PDA search or System call. -/
def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (kind : Kind) (e : Env) (keys : Nat → Key) (hash : Registry.Digest) :=
  Shape xs (receiver s p xs len) len kind ∧ BankAlias.Distinct keys xs.length ∧
    Rule s p xs len (selector kind) e hash

variable (h : Runtime s p xs len e keys kind)
include h

theorem decision (hash : Registry.Digest) :
    GovernProof.Success (RegisterWire.entry p s) ↔ Request s p xs len kind e keys hash := by
  have wire := h.input.wire
  have tag := h.input.tag
  constructor
  · rintro ⟨post,ok⟩
    have sh := BankRegTree.required wire tag ok
    exact ⟨sh,(BankAlias.distinct h.canonical).mp (original sh),
      ((BankRegReceipt.decision wire tag (fun _ => link h sh hash)).mp ⟨post,ok⟩).2⟩
  · rintro ⟨sh,_,rule⟩
    exact (BankRegReceipt.decision wire tag (fun _ => link h sh hash)).mpr ⟨sh.fits,rule⟩

theorem refused (hash : Registry.Digest) :
    (¬ Request s p xs len kind e keys hash) ↔
    ∃ code v, RegisterWire.entry p s = .err code v ∧
      OwnerReceipt.visible s (RegisterWire.entry p s) = s := by
  rw [← decision h hash]
  refine ⟨BankShape.rollback,?_⟩
  rintro ⟨_,_,bad,_⟩ ⟨_,ok⟩
  rw [bad] at ok
  contradiction

theorem effects (hash : Registry.Digest) (ok : RegisterWire.entry p s = .ok () t) :
    Effects s t p xs len (selector kind) e hash := by
  have sh := BankRegTree.required h.input.wire h.input.tag ok
  rw [route h.input.wire h.input.tag sh.fits] at ok
  exact BankRegRule.effects (link h sh hash) ok

omit h in
theorem settled (i : Engine.Inputs) (rt : Runtime s p xs len i.env keys kind)
    (profile : Profile (CreateRent.schedule s.rent) i.env (row s p xs 0) (cash xs 0))
    (price : CreateRent.Supported s.rent (BankRegAllocation.space (selector kind)))
    (ok : RegisterWire.entry p s = .ok () t) :
    BankRegSettlement.Projected s t p xs len (selector kind) i := by
  have sh := BankRegTree.required rt.input.wire rt.input.tag ok
  exact BankRegSettlement.settled i rt.input.wire rt.input.tag (fun _ => link rt sh i.digest)
    (BankRegTree.table rt.input.wire sh) (BankRegBank.distinct rt sh) profile price ok

end Program.BankRegDecision
