import BankExecFailure

namespace Program.BankExecCrossSigned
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
open BankExecCross

variable (h : BankExecCross.Context s p xs len e keys)
include h

theorem contract (hash : Registry.Digest) :
    BankExecOutcome.Contract s p xs len .cross e keys hash (Shape xs (receiver s p xs len) len) :=
  ⟨h.input.toBankInput,fun _ => BankExecCross.required h,fun sh => sh.start,
    BankExecCross.unique,fun sh => link h sh hash⟩

theorem output (hash : Registry.Digest) (sh : Shape xs (receiver s p xs len) len)
    (ok : RegisterWire.entry p s = .ok () post) :
    BankExecReport.Output s post p xs len .cross e hash := by
  have wire := h.input.wire
  have tag := h.input.selector
  have tab : Table s p xs len := ⟨wire.wire,wire.low,unique sh⟩
  have l := link h sh hash
  simp only [Linked] at l
  rw [route wire tag sh.start.fits] at ok
  change Register.cross (RegisterCross.payer p xs) (RegisterCross.margin p xs)
    (RegisterCross.dst p xs) (RegisterCross.system p xs) (OwnerPair.program p xs len) s =
      .ok () post at ok
  obtain ⟨b,w,t,u,op,saved,guard,last⟩ := (RegisterCross.run l.mapping.input).mp ok
  have call := (h.input.systemFrame sh.start b w op).1
  obtain ⟨⟨ready,addr,_⟩,alloc⟩ := CreateSingle.allocation l.mapping op
  obtain ⟨_,first,hdr,level⟩ := RegisterFrame.initial (e := e) (o := row s p xs 0) (m := row s p xs 1)
    alloc (l.key b w op) l.apart b
  rw [saved] at first
  cases first
  have view := l.inputs b w t op saved
  have valid := (RegisterCross.checked view.user).iff.mp ⟨u,guard⟩
  obtain ⟨_,step,done⟩ := RegisterCrossEntry.complete view level hdr guard
  rw [last] at step
  cases step
  refine BankExecReport.write (out := RegisterCross.initialized e (row s p xs 1) (row s p xs 2) b)
    tab tag sh.start call alloc done ⟨rfl,rfl,?_⟩ rfl ?_
  · have size : (row s p xs 1).data.length = 1698 := view.user.size
    simp [RegisterCross.initialized,RegisterCross.data,RegisterExec.record,RegisterExec.prefixBytes,
      field,size,Creation.zeros,asBytes,Wire.width,BankRegAllocation.space]
  · exact (RegisterCross.host ..).mpr ⟨ready,valid,b,addr,rfl⟩

theorem refused (hash : Registry.Digest) :
    (¬ BankExecOutcome.Request s p xs len .cross e keys hash (Shape xs (receiver s p xs len) len)) ↔
      ∃ code v, RegisterWire.entry p s = .err code v ∧
        OwnerReceipt.visible s (RegisterWire.entry p s) = s :=
  BankExecOutcome.refused (contract h hash)

theorem complete (hash : Registry.Digest) :
    BankExecOutcome.Receipt s p xs len .cross e keys hash (Shape xs (receiver s p xs len) len)
      (BankExecFailure.Refusal s p xs len .cross) (RegisterWire.entry p s) :=
  BankExecOutcome.complete (contract h hash) (fun _ => output h hash)
    (fun _ _ => BankExecFailure.failed h.input.wire h.input.selector (.inl rfl))

end Program.BankExecCrossSigned
