import BankFundReset

namespace Program.BankEpochReset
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

theorem signedTime (lo : 0 ≤ stop) (hi : stop < 2^63)
    (image : field risk 205 8 = enc 8 stop) : int risk 205 8 = stop := by
  have eq : Wire.read risk.data 205 8 = stop.toNat := by
    change decode (field risk 205 8) = _
    rw [image,enc,Int.emod_eq_of_lt lo (by omega),roundTrip _ _ (by omega)]
  rw [int,RiskWire.signed,eq]
  split <;> omega

structure Reset (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  progress : BankFinalizeEpoch.Progress s t p xs
  window : acc (row t p xs 4) = ⟨0,0,0,0,0⟩
  same : config (row t p xs 3) = config (row s p xs 3)
  cap : FundConfig.Valid (row t p xs 3)
  adjacent : FundContext.start (row t p xs 2) (row t p xs 3) = int (row s p xs 2) 205 8

theorem reset (h : BankFundRuntime.Finalizer s p xs len e keys)
    (cfg : BankFundRuntime.Configured s p xs len) (n : xs.length ≠ 8)
    (ok : Fund.entry p s = .ok () t) : Reset s t p xs := by
  obtain ⟨⟨sel,_,_,valid⟩,progress,out⟩ := BankFinalDecision.accepted h cfg n ok
  have sz := sel.2.1
  subst len
  have body := BankFinalDecision.requires h sel ok
  have bound := cfg sel body
  have link := BankFinalize.linked (BankFundRuntime.links h sel body) bound
  have width : (row s p xs 2).data.length = 243 := link.im.asize
  have same : config (row t p xs 3) = config (row s p xs 3) :=
    BankFundReset.schedule link.im.fs (risk := row s p xs 2)
      (stop := FundFinalPlan.next (row s p xs 2) (row s p xs 3)) out.funding
  have zero := BankFundReset.zeroWindow link.im.xs (risk := row s p xs 2) out.accumulator
  refine ⟨progress,BankFundReset.reset zero,same,?_,?_⟩
  · rw [FundConfig.Valid,same];exact bound
  have stamp := (BankFinalizeWords.fields _ (row s p xs 3)
    (FundEpoch.total (row s p xs 2) (row s p xs 3) (row s p xs 4))
    (FundRisk.seq (row s p xs 2)) width).2.2
  have ready : (config (row s p xs 3)).seconds ≤ int (row s p xs 2) 205 8 := valid.1.2.1
  have time : int (row t p xs 2) 205 8 = FundFinalPlan.next (row s p xs 2) (row s p xs 3) :=
    signedTime (by unfold FundFinalPlan.next;omega) valid.2.2.2.2.1.1
      (by rw [field,out.risk];exact stamp)
  rw [FundContext.start,time,same,FundFinalPlan.next]
  omega

end Program.BankEpochReset
