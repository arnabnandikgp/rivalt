import BankEpochAccumulator

namespace Program.BankEpochStep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleRuntime
open BankSampleInterval BankHeldInterval BankCloseValue FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {x f prev risk fund : Raw}
    {sched : Epoch.Schedule} {start stop finish : Int}
open BankEpochBook
variable {points : List Point} {point : Point} {time : Int}
open BankEpochAccumulator

def Within (cfg : Epoch.Schedule) (deadline : Int) (record : Raw) (history : List Point) :=
  Represents cfg (deadline - cfg.seconds) record history ∧
    ordered (deadline - cfg.seconds) history deadline

theorem initial (cfg : Epoch.Schedule) (deadline : Int) (zero : (acc x).seq = 0) :
    Within cfg deadline x [] :=
  ⟨empty cfg _ zero,by rw [ordered];omega⟩

theorem transfer (h : Within sched stop x points) (same : prev.data = x.data) :
    Within sched stop prev points := ⟨BankEpochAccumulator.transfer h.1 same,h.2⟩

theorem before {c : RiskWire.Clock} {ix : Bytes} (terms : report c risk fund x ix = true) :
    c.time < int risk 205 8 := by
  simp only [report,Bool.and_eq_true,decide_eq_true_eq] at terms
  exact terms.1.1.1.1.1.1.1.2

def samplePoint (t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) : Point :=
  ⟨e.clock.time,(acc (row t p xs 7)).rate⟩

theorem append (h : Sampler s p xs len e keys) (cfg : Configured s p xs len) (n : xs.length = 8)
    (ok : Fund.entry p s = .ok () t)
    (input : Within (config (row s p xs 6)) (int (row s p xs 5) 205 8) (row s p xs 7) points) :
    Within (config (row s p xs 6)) (int (row s p xs 5) 205 8) (row t p xs 7)
      (samplePoint t p xs e :: points) := by
  obtain ⟨_,_,_,_,rule,_⟩ := BankSampleDecision.accepted h cfg n ok
  obtain ⟨_,_,terms,_,_,_,plan,_⟩ :=
    (FundSampleHost.host e _ _ _ _ _ _ _ _ _ h.now _ _).mp rule.2.2.2
  have step := (applied h cfg n ok).1
  obtain ⟨begins,after⟩ := plan.2.1
  exact ⟨BankEpochAccumulator.append input.1 step begins after,
    before terms,BankEpochAccumulator.order input.1 begins after⟩

theorem close (h : BankFundRuntime.Finalizer s p xs len e keys)
    (cfg : BankFundRuntime.Configured s p xs len) (n : xs.length ≠ 8)
    (ok : Fund.entry p s = .ok () t)
    (input : Within (config (row s p xs 3)) (int (row s p xs 2) 205 8) (row s p xs 4) points) :
    let risk := row s p xs 2
    let fund := row s p xs 3
    let deadline := int risk 205 8
    let sum := BankEpochBook.measure (config fund) points deadline
    sum.2 + missed (config fund) (deadline - (config fund).seconds) points deadline =
      (config fund).seconds ∧
    Settled s t e.clock (row s p xs 1) risk fund (row s p xs 4) (row t p xs 2) sum := by
  have partition := BankEpochBook.partition (config (row s p xs 3)) input.2
  have done := settled h cfg n ok
  unfold FundEpoch.total at done
  rw [BankEpochAccumulator.read input.1] at done
  exact ⟨by omega,done⟩

end Program.BankEpochStep
