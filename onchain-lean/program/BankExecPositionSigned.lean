import BankExecFields

namespace Program.BankExecPositionSigned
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
open BankExecStart
open RegisterPosition (ip dst margin)

open BankExecPosition
variable (h : Context s p xs len e keys hash)
include h

theorem link (sh : Shape xs (receiver s p xs len) len) :
    Linked s p xs len .position e hash := by
  have count : xs.length = 6 := sh.start.fits.1
  have idx : 4 < xs.length := by omega
  have wire := h.input.wire
  have tab : Table s p xs len := ⟨wire.wire,wire.low,unique sh⟩
  have pre : Prefix s p xs len 4 := prepared h.input sh.start
  have map := BankExecStart.mapping h.input sh.start (unique sh)
  simp only [dest,BankRegAllocation.system,BankRegWire.count,show 6-2 = (4:Nat) from rfl,
    show 6-1 = (5:Nat) from rfl,show 4-1 = (3:Nat) from rfl] at map
  simp only [Linked]
  refine ⟨?_,h.digest sh⟩
  constructor
  · exact wire.wire
  · exact count
  · exact BankRegTerms.payload wire h.input.selector sh.start.fits
  · exact map
  · intro b w op
    have call := (pre.frame b w op).1
    exact (accountKey tab (BankObserved.initial s) call idx (i := 3) (by decide) (by decide)).bytes
  · exact BankSetupSpace.key tab (i := 3) (by decide) idx
  · intro b w t op saved
    exact BankExecFields.positionView h sh op saved

theorem contract :
    BankExecOutcome.Contract s p xs len .position e keys hash (Shape xs (receiver s p xs len) len) :=
  ⟨h.input.toBankInput,fun _ => BankExecFields.required h,fun sh => sh.start,
    BankExecPosition.unique,link h⟩

theorem output (sh : Shape xs (receiver s p xs len) len)
    (ok : RegisterWire.entry p s = .ok () post) :
    BankExecReport.Output s post p xs len .position e hash := by
  have wire := h.input.wire
  have tag := h.input.selector
  have tab : Table s p xs len := ⟨wire.wire,wire.low,unique sh⟩
  have l := (link h sh).1
  rw [route wire tag sh.start.fits] at ok
  change Register.position (RegisterPosition.payer p xs) (lay p xs)
    (margin p xs) (ip p xs) (dst p xs) (RegisterPosition.system p xs)
    (OwnerPair.program p xs len) s = .ok () post at ok
  obtain ⟨b,w,t,u,op,saved,guard,last⟩ := (RegisterPosition.run l.mapping.input).mp ok
  have call := (h.input.systemFrame sh.start b w op).1
  obtain ⟨⟨ready,addr,_⟩,alloc⟩ := CreateSingle.allocation l.mapping op
  obtain ⟨_,first,hdr,level⟩ := RegisterFrame.initial (e := e) (o := row s p xs 0) (m := row s p xs 3)
    alloc (l.key b w op) l.apart b
  rw [saved] at first
  cases first
  have view := l.inputs b w t op saved
  have good := (RegisterPositionGuard.checked view.checks).iff.mp ⟨u,guard⟩
  obtain ⟨invalid,done⟩ := RegisterPositionPlace.result view level hdr guard
  have valid : RegisterShard.valid (RegisterPosition.count (row s p xs 1)) := by
    apply Classical.byContradiction
    intro bad
    obtain ⟨v,failure⟩ := invalid bad
    rw [failure] at last
    contradiction
  obtain ⟨_,step,written⟩ := done valid
  rw [step] at last
  cases last
  refine BankExecReport.write
    (out := RegisterPosition.initialized e (row s p xs 1) (row s p xs 3) (row s p xs 4) b)
    tab tag sh.start call alloc written ⟨rfl,rfl,?_⟩ rfl ?_
  · have size : (row s p xs 1).data.length = 64 := view.checks.layout.size
    simp [RegisterPosition.initialized,RegisterPosition.data,RegisterExec.record,RegisterExec.prefixBytes,
      field,size,Creation.zeros,asBytes,Wire.width,BankRegAllocation.space]
  · exact (RegisterPosition.host _ _ _ _ _ _ _ _ _ (h.digest sh)).mpr
      ⟨ready,good,valid,b,addr,rfl⟩

theorem refused :
    (¬ BankExecOutcome.Request s p xs len .position e keys hash (Shape xs (receiver s p xs len) len)) ↔
      ∃ code v, RegisterWire.entry p s = .err code v ∧
        OwnerReceipt.visible s (RegisterWire.entry p s) = s :=
  BankExecOutcome.refused (contract h)

theorem complete :
    BankExecOutcome.Receipt s p xs len .position e keys hash (Shape xs (receiver s p xs len) len)
      (BankExecFailure.Refusal s p xs len .position) (RegisterWire.entry p s) :=
  BankExecOutcome.complete (contract h) (fun _ => output h)
    (fun _ _ => BankExecFailure.failed h.input.wire h.input.selector (.inr rfl))

end Program.BankExecPositionSigned
