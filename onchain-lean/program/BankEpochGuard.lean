import BankEpochCode

namespace Program.BankEpochGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Epoch FundFinalPlan FundChunk FundEpochContext FundEpoch

def admission (cfg : Schedule) (start stop : Int) (accum : Acc) :
    Decidable (FundInterval.Admitted cfg start stop accum) := by
  unfold FundInterval.Admitted FundInterval.Initial FundInterval.Window FundInterval.Room
  split <;> infer_instance

def expected (c : RiskWire.Clock) (a f x : Raw) : Option Ptr :=
  letI := admission (config f) (FundContext.start a f) (int a 205 8) (acc x)
  if int a 205 8 ≤ c.time then
    (if FundInterval.Admitted (config f) (FundContext.start a f) (int a 205 8) (acc x)
      then (none : Option Ptr) else some 6032).or
        (BankDecisionCode.expected f (close a) c.time.toNat (total a f x).2)
  else some 6032

theorem decideEpoch {e : Ptr} (h : FundEpochContext.Input s fp xp stop now e a f x c) :
    outcome (Fund.decideEpoch fp xp stop now e s) = expected c a f x := by
  have cap : loadU16 fp 51 s = .ok (s.readU16 (fp+51)) s := rfl
  have allocStep : stackAlloc 24 s = .ok (tmp s) (alloc s) := rfl
  rw [parts,staged]
  apply BankGateCode.read (FundContext.seconds h.fund h.fs)
  apply BankGateCode.read cap
  apply BankGateCode.read (FundContext.mark h.fund h.fs h.count)
  unfold expected
  apply BankGateCode.gateThen (stamp h)
  intro time
  apply BankGateCode.read allocStep
  have pre := FundThrough.run (place h) (previous h) h.window 6032
  have eq : Integrated a f x (total a f x) ↔
      FundInterval.Admitted (config f) (FundContext.start a f) (int a 205 8) (acc x) := by
    rw [Integrated,FundInterval.host,and_iff_left rfl]
  letI := admission (config f) (FundContext.start a f) (int a 205 8) (acc x)
  apply BankFundOutcome.carry (classified pre (BankIntegralCode.through _ _ _ _ _ _))
  intro t success
  obtain ⟨yes,result⟩ := pre.committed success
  exact BankEpochCode.step h time (eq.mpr yes) result

end Program.BankEpochGuard
