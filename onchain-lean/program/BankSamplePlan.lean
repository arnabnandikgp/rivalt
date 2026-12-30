import BankReportWrite

namespace Program.BankSamplePlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Epoch FundSampleData FundSampleFrame FundSampleHost FundSampleFinish FundBuffer FundSampleSpace
open FundSampleStage BankGuarded
variable {rp i clk : Ptr} {rep risk fund prev : Raw} {ix : Bytes} {price : Quotient}
    (h : FundSampleSpace.Input s rp mp ap fp xp i clk rep m risk fund prev ix c)

def expected (c : RiskWire.Clock) (risk fund prev : Raw) : Option Ptr :=
  letI : Decidable (Guard c risk fund prev) := by unfold Guard;infer_instance
  if Guard c risk fund prev ∧
      (through (config fund) (FundContext.start risk fund) c.time (acc prev)).isSome = true ∧
      (Transfer.next (acc prev).seq).isSome = true then none else some 6031

theorem admitted (ok : premium (FundFields.decodeDepth risk fund ix) = some price) :
    expected c risk fund prev = none ↔ ∃ y seq, Plan c risk fund prev ix price y seq := by
  simp only [expected,Plan,ok,true_and]
  split
  · rename_i yes
    simp only [Option.isSome_iff_exists] at yes
    obtain ⟨valid,⟨y,a⟩,⟨seq,b⟩⟩ := yes
    exact ⟨fun _ => ⟨y,seq,valid,a,b⟩,fun _ => rfl⟩
  · rename_i no
    simp only [Option.isSome_iff_exists] at no
    exact ⟨by intro h;contradiction,fun ⟨y,seq,g,a,b⟩ => (no ⟨g,⟨y,a⟩,⟨seq,b⟩⟩).elim⟩

include h in
theorem run (st : Stage s t (buf s) c price) (clock : now.toBitVec.toInt = c.time)
    (ok : premium (FundFields.decodeDepth risk fund ix) = some price) :
    outcome (FundSampleCore.core rp mp ap fp xp i (buf s) now t) = expected c risk fund prev := by
  by_cases yes : expected c risk fund prev = none
  · obtain ⟨_,_,plan⟩ := (admitted ok).mp yes
    obtain ⟨_,step,_⟩ := FundSampleCore.complete h st clock plan
    rw [yes,step];rfl
  have error : expected c risk fund prev = some 6031 := by
    unfold expected at yes ⊢
    split
    · exact (yes (ite_eq_left ‹_›)).elim
    · rfl
  rw [error]
  cases op : FundSampleCore.core rp mp ap fp xp i (buf s) now t with
  | ok v u =>
    cases v
    obtain ⟨_,_,plan,_⟩ := FundSampleCore.committed h st clock ok op
    exact (yes ((admitted ok).mpr ⟨_,_,plan⟩)).elim
  | err n u =>
    rw [BankReportWrite.core h st clock n u op];rfl

end Program.BankSamplePlan
