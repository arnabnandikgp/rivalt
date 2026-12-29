import BankResidualFailure

namespace Program.BankResidualSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow BankRegMiddle
variable {op : Op} {g d pid sys buf count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open BankRegAllocation BankExecWindow RegisterLookup GovernCheck
open BankRegWrite BankSetupLedger BankExecStart
variable {events : List Bytes} {out : Raw}
open RegisterResidualRoute (domainPtr margin dst payer)
open BankResidualArea


open BankResidualInput BankResidualLink
variable (h : Context s p xs len e keys)
include h

theorem output (hash : Registry.Digest) (sh : Shape xs (receiver s p xs len) len)
    (ok : RegisterWire.entry p s = .ok () post) :
    BankExecReport.Output s post p xs len .residual e hash := by
  have wire := h.input.wire
  have tag := h.input.selector
  have tab : Table s p xs len := ⟨wire.wire,wire.low,unique sh⟩
  have l := link h sh hash
  simp only [Linked] at l
  rw [route wire tag sh.start.fits] at ok
  change Register.residual (payer p xs) (domainPtr p xs) (margin p xs)
    (dst p xs) (RegisterResidualRoute.system p xs) (OwnerPair.program p xs len) s = .ok () post at ok
  obtain ⟨t,b,w,u,yes,op,check,last⟩ := (RegisterResidualRoute.run l.fresh _ _ _).mp ok
  have call := (h.frame sh.start t b w yes op).1
  have cfg := (RegisterResidualRoute.domain l.cfg l.info l.len).iff.mp ⟨t,yes⟩
  obtain ⟨⟨ready,addr,_⟩,alloc⟩ := CreateSingle.allocation (l.mapping t yes) op
  have view := l.inputs t b w yes op
  have valid := (RegisterResidual.checked (d := row s p xs 1) view.user view.domain).iff.mp ⟨u,check⟩
  obtain ⟨_,step,written,_⟩ := RegisterResidualEntry.complete view alloc.zero check b
  rw [last] at step
  cases step
  refine BankExecReport.write
    (out := RegisterResidual.initialized e (row s p xs 1) (row s p xs 2) (row s p xs 3) b)
    tab tag sh.start call alloc written ⟨rfl,rfl,?_⟩ rfl ?_
  · have size : (row s p xs 2).data.length = 1698 := l.len
    simp [RegisterResidual.initialized,RegisterResidual.record,field,size,Creation.zeros,asBytes,
      Wire.width,BankRegAllocation.space]
  · exact (RegisterResidual.host ..).mpr ⟨ready,cfg,valid,b,addr,rfl⟩

theorem refused (hash : Registry.Digest) :
    (¬ BankExecOutcome.Request s p xs len .residual e keys hash (Shape xs (receiver s p xs len) len)) ↔
      ∃ code v, RegisterWire.entry p s = .err code v ∧
        OwnerReceipt.visible s (RegisterWire.entry p s) = s :=
  BankExecOutcome.refused (contract h hash)

theorem complete (hash : Registry.Digest) :
    BankExecOutcome.Receipt s p xs len .residual e keys hash (Shape xs (receiver s p xs len) len)
      (BankResidualFailure.Refusal s p xs len) (RegisterWire.entry p s) :=
  BankExecOutcome.complete (contract h hash) (fun _ => output h hash)
    (fun _ _ => BankResidualFailure.failed h.input.wire h.input.selector)

end Program.BankResidualSigned
