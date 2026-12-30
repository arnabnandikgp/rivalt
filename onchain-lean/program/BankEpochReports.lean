import BankEpochStep

namespace Program.BankEpochReports
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleRuntime
open BankSampleInterval BankHeldInterval BankCloseValue FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {x f prev risk fund : Raw}
    {sched : Epoch.Schedule} {start stop finish : Int}
open BankEpochBook
variable {points : List Point} {point : Point} {time : Int}
open BankEpochAccumulator
open BankEpochStep

/- One deadline and schedule only. Between signed invocations retain
only the preceding accumulator data. The caller still supplies the
runtime and initialized configuration evidence for each invocation. -/
inductive Reports (cfg : Epoch.Schedule) (deadline : Int) : Raw → List Point → Prop
  | empty {x : Raw} (zero : (acc x).seq = 0) : Reports cfg deadline x []
  | accept {prior : Raw} {history : List Point} {s t : SvmState}
      {p len : Ptr} {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
      (prefixes : Reports cfg deadline prior history)
      (bank : Sampler s p xs len e keys) (bound : Configured s p xs len)
      (n : xs.length = 8) (handoff : (row s p xs 7).data = prior.data)
      (schedule : config (row s p xs 6) = cfg) (stop : int (row s p xs 5) 205 8 = deadline)
      (ok : Fund.entry p s = .ok () t) :
      Reports cfg deadline (row t p xs 7) (samplePoint t p xs e :: history)
  | refuse {prior : Raw} {history : List Point} {s t : SvmState}
      {p len code : Ptr} {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
      (prefixes : Reports cfg deadline prior history)
      (bank : Sampler s p xs len e keys) (bound : Configured s p xs len)
      (n : xs.length = 8) (handoff : (row s p xs 7).data = prior.data)
      (failed : Fund.entry p s = .err code t) :
      Reports cfg deadline (row (OwnerReceipt.visible s (Fund.entry p s)) p xs 7) history

theorem represented (reports : Reports sched stop x points) : Within sched stop x points := by
  induction reports with
  | empty zero => exact BankEpochStep.initial _ _ zero
  | accept _ bank bound n handoff schedule deadline ok prior =>
    rw [← schedule,← deadline] at prior ⊢
    exact BankEpochStep.append bank bound n ok (BankEpochStep.transfer prior handoff)
  | refuse _ _ _ _ handoff failed prior =>
    rw [failed]
    exact BankEpochStep.transfer prior handoff

theorem settlement (reports : Reports sched stop x points)
    (bank : BankFundRuntime.Finalizer s p xs len e keys)
    (cfg : BankFundRuntime.Configured s p xs len) (n : xs.length ≠ 8)
    (handoff : (row s p xs 4).data = x.data)
    (schedule : config (row s p xs 3) = sched) (deadline : int (row s p xs 2) 205 8 = stop)
    (ok : Fund.entry p s = .ok () t) :
    let sum := BankEpochBook.measure sched points stop
    (acc x).seq.toNat = points.length ∧
    sum.2 + missed sched (stop - sched.seconds) points stop = sched.seconds ∧
    Settled s t e.clock (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs 4) (row t p xs 2) sum := by
  have input := represented reports
  rw [← schedule,← deadline] at input ⊢
  exact ⟨input.1.1,BankEpochStep.close bank cfg n ok (BankEpochStep.transfer input handoff)⟩

end Program.BankEpochReports
