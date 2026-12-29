import BankMarkPair

namespace Program.BankMarkSettlement
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankObservationRuntime BankBoundary
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {m st a b f r d : Raw} {i j n k : Nat}
open BankSlices
open BankMarkFields
open BankMarkAccepted
open BankMarkPair

/-! The decision inside FundingWire.finish after coverage integration.
Later fixed-width bounds, state writes and logging are separate. -/
def initial (a : Raw) : Rivalt.Funding.Index := ⟨read a.data 197 8,FundingWire.int a 181 16⟩

def decideEpoch (a b : Raw) (epoch now : Nat) (integral : Int) (covered : Nat) :=
  Epoch.settle (initial a) (FundingWire.config b) epoch now (deadline a).toNat
    (closingPrice b).toNat integral covered (FundingWire.validMark b (deadline a))

def terms (r a b : Raw) (epoch now : Nat) (integral : Int) (covered : Nat) :
    Option Epoch.Decision :=
  let s := initial a
  let stop := (deadline a).toNat
  let cfg := FundingWire.config b
  let rate := Epoch.increment cfg (RiskWire.signed r.data 135 16).toNat integral covered
  if epoch ≠ s.epoch ∨ now < stop then none
  else if 4*cfg.seconds ≤ 5*covered ∧ deadline a ≤ RiskWire.signed r.data 127 8 + 600 then
    some ⟨⟨s.epoch+1,s.ticks+rate.ticks⟩,0,rate⟩
  else if now < stop+cfg.grace then none
  else some ⟨⟨s.epoch+1,s.ticks⟩,if 5*covered < 4*cfg.seconds then 1 else 2,⟨0,0,1⟩⟩

theorem priority (h : Closing r a b) (epoch now : Nat) (integral : Int) (covered : Nat) :
    decideEpoch a b epoch now integral covered = terms r a b epoch now integral covered := by
  have age := h.age
  unfold eligible at age
  simp only [decideEpoch,terms,Epoch.settle,Rivalt.Funding.finalize,h.price,age]
  by_cases bad : epoch ≠ (initial a).epoch ∨ now < (deadline a).toNat
  · simp only [bad,ite_true];rfl
  simp only [bad,ite_false]
  by_cases short : 5*covered < 4*(FundingWire.config b).seconds
  · simp only [Nat.not_le.mpr short,false_and,ite_false,short,ite_true]
    split <;> rfl
  simp only [Nat.le_of_not_lt short,true_and,short,ite_false]
  split
  · rfl
  split <;> rfl

end Program.BankMarkSettlement
