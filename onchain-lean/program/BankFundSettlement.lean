import BankFundSigned

namespace Program.BankFundSettlement
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace

open BankFundService

open BankSetupLedger CreateBank
variable {o a f accRaw riskOut fundOut accOut sys : Raw} {r : Rent.Schedule}
    {amount : UInt64}

abbrev op : Engine.Entry := ⟨fundTag,"initialize_funding",.observation⟩
def report (o c dom market st riskOut fundOut accOut sys : Raw) : Engine.Report :=
  ⟨true,[o,c,dom,market,st,riskOut,fundOut,accOut,sys],[],none⟩

variable (profile : Profile r e o amount.toNat) (terms : Target r o f sys 283)
    (state : Target r o accRaw sys 150)
include profile terms state

theorem plan (c dom market st a : Raw) (x₁ x₂ x₃ x₄ x₅ x₈ : UInt64) :
    Rent.steps r e.runtime op [o,c,dom,market,st,a,f,accRaw,sys]
      [amount.toNat,x₁.toNat,x₂.toNat,x₃.toNat,x₄.toNat,x₅.toNat,0,0,x₈.toNat] =
      some [charge r e o f 283,charge r e o accRaw 150] := by
  obtain ⟨payer,wf,pf,_,df,ef⟩ := terms.ready
  obtain ⟨_,wx,px,_,dx,ex⟩ := state.ready
  simp [Creation.payer] at payer
  simp [Rent.steps,Rent.allocations,charge,List.mapM_cons,payer.1.1.1,payer.1.1.2,
    profile.payer,profile.ordinary,profile.empty,terms.distinct,wf,pf,df,ef,terms.price,terms.bounded,
    state.distinct,wx,px,dx,ex,state.price,state.bounded,guard]

variable (c dom market st : Raw) (x₁ x₂ x₃ x₄ x₅ x₈ : UInt64)
    (unchanged : riskOut.account = a.account)
    (fl : fundOut.data.length = 283) (fk : fundOut.account.key = f.account.key)
    (fp : fundOut.account.program = e.runtime.clearing)
    (al : accOut.data.length = 150) (ak : accOut.account.key = accRaw.account.key)
    (ap : accOut.account.program = e.runtime.clearing)
    (paid : Rent.minimum r 283 + Rent.minimum r 150 ≤ amount.toNat)
include c dom market st x₁ x₂ x₃ x₄ x₅ x₈ unchanged fl fk fp al ak ap paid

theorem settled :
    Rent.settle r e.runtime [o,c,dom,market,st,a,f,accRaw,sys]
      [o,c,dom,market,st,riskOut,fundOut,accOut,sys]
      [amount.toNat,x₁.toNat,x₂.toNat,x₃.toNat,x₄.toNat,x₅.toNat,0,0,x₈.toNat] =
      some ([amount.toNat-(Rent.minimum r 283+Rent.minimum r 150),x₁.toNat,x₂.toNat,x₃.toNat,
        x₄.toNat,x₅.toNat,Rent.minimum r 283,Rent.minimum r 150,x₈.toNat],
        [(charge r e o f 283).call,(charge r e o accRaw 150).call]) := by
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
    let old := [o,c,dom,market,st,a,f,accRaw,sys]
    let prior := [amount.toNat,x₁.toNat,x₂.toNat,x₃.toNat,x₄.toNat,x₅.toNat,0,0,x₈.toNat]
    let steps := [charge r e o f 283,charge r e o accRaw 150]
    let calls := steps.map Rent.Step.call
    let done := report o c dom market st riskOut fundOut accOut sys
    let payment := Rent.minimum r 283 + Rent.minimum r 150
    let next := [amount.toNat-payment,x₁.toNat,x₂.toNat,x₃.toNat,x₄.toNat,x₅.toNat,
      Rent.minimum r 283,Rent.minimum r 150,x₈.toNat]
    Rent.finalize r e.runtime old prior steps done =
      some (if Residual r amount.toNat payment then ⟨done,next,calls,calls⟩
        else ⟨Engine.stop old,prior,[],calls⟩) := by
  have result := settled profile terms state c dom market st x₁ x₂ x₃ x₄ x₅ x₈ unchanged fl fk fp al ak ap paid
  exact BankSetupLedger.success (ss := [charge r e o f 283,charge r e o accRaw 150])
    (report := report o c dom market st riskOut fundOut accOut sys)
    rfl (Nat.add_pos_left terms.price _) paid result

end Program.BankFundSettlement
