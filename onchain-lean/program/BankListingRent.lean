import BankListingDecision

namespace Program.BankListingRent
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankSetupLedger CreateBank
variable {o a f stateRaw domainOut marketOut stateOut sys : Raw} {r : Rent.Schedule}
    {amount : UInt64}

abbrev op : Engine.Entry := BankCreationRent.entry .listing
def report (o c domainOut marketOut stateOut sys : Raw) : Engine.Report :=
  ⟨true,[o,c,domainOut,marketOut,stateOut,sys],[],none⟩

variable (profile : Profile r e o amount.toNat) (terms : Target r o f sys 83)
    (state : Target r o stateRaw sys 51)
include profile terms state

theorem plan (c a : Raw) (x₁ x₂ x₅ : UInt64) :
    Rent.steps r e.runtime op [o,c,a,f,stateRaw,sys]
      [amount.toNat,x₁.toNat,x₂.toNat,0,0,x₅.toNat] =
      some [charge r e o f 83,charge r e o stateRaw 51] := by
  obtain ⟨payer,wf,pf,_,df,ef⟩ := terms.ready
  obtain ⟨_,wx,px,_,dx,ex⟩ := state.ready
  simp [Creation.payer] at payer
  simp [op,BankCreationRent.entry,BankCreateWire.word,Rent.steps,Rent.allocations,charge,List.mapM_cons,payer.1.1.1,payer.1.1.2,
    profile.payer,profile.ordinary,profile.empty,terms.distinct,wf,pf,df,ef,terms.price,terms.bounded,
    state.distinct,wx,px,dx,ex,state.price,state.bounded,guard]

variable (c : Raw) (x₁ x₂ x₅ : UInt64)
    (unchanged : domainOut.account = a.account)
    (fl : marketOut.data.length = 83) (fk : marketOut.account.key = f.account.key)
    (fp : marketOut.account.program = e.runtime.clearing)
    (al : stateOut.data.length = 51) (ak : stateOut.account.key = stateRaw.account.key)
    (ap : stateOut.account.program = e.runtime.clearing)
    (paid : Rent.minimum r 83 + Rent.minimum r 51 ≤ amount.toNat)
include c x₁ x₂ x₅ unchanged fl fk fp al ak ap paid

theorem settled :
    Rent.settle r e.runtime [o,c,a,f,stateRaw,sys]
      [o,c,domainOut,marketOut,stateOut,sys]
      [amount.toNat,x₁.toNat,x₂.toNat,0,0,x₅.toNat] =
      some ([amount.toNat-(Rent.minimum r 83+Rent.minimum r 51),x₁.toNat,x₂.toNat,Rent.minimum r 83,Rent.minimum r 51,x₅.toNat],
        [(charge r e o f 83).call,(charge r e o stateRaw 51).call]) := by
  obtain ⟨payer,wf,pf,_,df,ef⟩ := terms.ready
  obtain ⟨_,wx,px,_,dx,ex⟩ := state.ready
  simp [Creation.payer] at payer
  have fits (v : UInt64) : v.toNat < 18446744073709551616 := v.toNat_lt
  simp [Rent.settle,Rent.collect,Rent.charge,Rent.create,charge,guard,unchanged,fl,fk,fp,al,ak,ap,
    show (0#256) ≠ e.runtime.clearing from profile.clearing.symm,profile.token,fits,
    terms.distinct,terms.price,terms.bounded,paid,pf,wf,ef,df,
    state.distinct,state.price,state.bounded,px,wx,ex,dx,
    profile.payer,profile.empty,profile.ordinary,payer.1.1.1,payer.1.1.2]

theorem final :
    let old := [o,c,a,f,stateRaw,sys]
    let prior := [amount.toNat,x₁.toNat,x₂.toNat,0,0,x₅.toNat]
    let steps := [charge r e o f 83,charge r e o stateRaw 51]
    let calls := steps.map Rent.Step.call
    let done := report o c domainOut marketOut stateOut sys
    let payment := Rent.minimum r 83 + Rent.minimum r 51
    let next := [amount.toNat-payment,x₁.toNat,x₂.toNat,
      Rent.minimum r 83,Rent.minimum r 51,x₅.toNat]
    Rent.finalize r e.runtime old prior steps done =
      some (if Residual r amount.toNat payment then ⟨done,next,calls,calls⟩
        else ⟨Engine.stop old,prior,[],calls⟩) := by
  have result := settled profile terms state c x₁ x₂ x₅ unchanged fl fk fp al ak ap paid
  exact BankSetupLedger.success (ss := [charge r e o f 83,charge r e o stateRaw 51])
    (report := report o c domainOut marketOut stateOut sys)
    rfl (Nat.add_pos_left terms.price _) paid result

end Program.BankListingRent
