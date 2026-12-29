import BankSetupLedger
import BankRiskSigned

namespace Program.BankRiskSettlement
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open CreateBank BankSetupWire
variable {o a sys out : Raw} {r : Rent.Schedule} {width : Nat}
open BankSetupLedger
variable {c d m st : Raw} {x x₁ x₂ x₃ x₄ x₆ : UInt64}

abbrev op : Engine.Entry := ⟨riskTag,"initialize_local_risk",.observation⟩
def report (o c d m st out sys : Raw) : Engine.Report := ⟨true,[o,c,d,m,st,out,sys],[],none⟩

variable (profile : Profile r e o x.toNat) (target : Target r o a sys 243)
include profile target

theorem plan (c d m st : Raw) (x₁ x₂ x₃ x₄ x₆ : UInt64) :
    Rent.steps r e.runtime op [o,c,d,m,st,a,sys]
      [x.toNat,x₁.toNat,x₂.toNat,x₃.toNat,x₄.toNat,0,x₆.toNat] =
      some [charge r e o a 243] := by
  obtain ⟨payer,writable,owner,_,empty,exe⟩ := target.ready
  simp [Creation.payer] at payer
  simp [Rent.steps,Rent.allocations,charge,List.mapM_cons,payer.1.1.1,payer.1.1.2,
    profile.payer,profile.ordinary,profile.empty,target.distinct,writable,owner,empty,exe,
    target.price,target.bounded,guard]

theorem settled (c d m st : Raw) (x₁ x₂ x₃ x₄ x₆ : UInt64)
    (length : out.data.length = 243) (key : out.account.key = a.account.key)
    (prog : out.account.program = e.runtime.clearing) (paid : Rent.minimum r 243 ≤ x.toNat) :
    Rent.settle r e.runtime [o,c,d,m,st,a,sys] [o,c,d,m,st,out,sys]
      [x.toNat,x₁.toNat,x₂.toNat,x₃.toNat,x₄.toNat,0,x₆.toNat] =
      some ([x.toNat-Rent.minimum r 243,x₁.toNat,x₂.toNat,x₃.toNat,x₄.toNat,Rent.minimum r 243,x₆.toNat],
        [(charge r e o a 243).call]) := by
  obtain ⟨payer,writable,owner,_,empty,exe⟩ := target.ready
  simp [Creation.payer] at payer
  have fits (v : UInt64) : v.toNat < 18446744073709551616 := v.toNat_lt
  simp [Rent.settle,Rent.collect,Rent.charge,Rent.create,charge,guard,key,prog,length,
    show (0#256) ≠ e.runtime.clearing from profile.clearing.symm,profile.token,fits,
    target.distinct,target.price,target.bounded,paid,owner,writable,exe,empty,
    profile.payer,profile.empty,profile.ordinary,payer.1.1.1,payer.1.1.2]

theorem final (c d m st : Raw) (x₁ x₂ x₃ x₄ x₆ : UInt64)
    (length : out.data.length = 243) (key : out.account.key = a.account.key)
    (prog : out.account.program = e.runtime.clearing) (paid : Rent.minimum r 243 ≤ x.toNat) :
    let old := [o,c,d,m,st,a,sys]
    let prior := [x.toNat,x₁.toNat,x₂.toNat,x₃.toNat,x₄.toNat,0,x₆.toNat]
    let step := charge r e o a 243
    let done := report o c d m st out sys
    let next := [x.toNat-step.cost,x₁.toNat,x₂.toNat,x₃.toNat,x₄.toNat,step.cost,x₆.toNat]
    Rent.finalize r e.runtime old prior [step] done =
      some (if Residual r x.toNat step.cost then ⟨done,next,[step.call],[step.call]⟩
        else ⟨Engine.stop old,prior,[],[step.call]⟩) := by
  have result := settled profile target c d m st x₁ x₂ x₃ x₄ x₆ length key prog paid
  exact BankSetupLedger.success (ss := [charge r e o a 243])
    (report := report o c d m st out sys) rfl target.price paid result

end Program.BankRiskSettlement
