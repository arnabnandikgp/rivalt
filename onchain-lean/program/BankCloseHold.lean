import BankClosePolicy

namespace Program.BankCloseHold
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleForm BankSampleRuntime
open BankSampleDecision BankSampleProgress FundSampleData FundSampleHost FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {post x a f : Raw} {ix : Bytes}
    {now seq : UInt64} {price : Epoch.Quotient} {y : Int × Nat}
open BankSampleInterval
variable {prior next : Raw} {start stop finish : Int}
open BankHeldInterval
variable {market risk fund prev riskAfter : Raw} {c : RiskWire.Clock}
open BankCloseValue

theorem held (nonzero : (acc prev).seq.toNat > 0) (accepted : (acc prev).accepted = start)
    (closed : Settled s t c market risk fund prev riskAfter (FundEpoch.total risk fund prev)) :
    start ≤ int risk 205 8 ∧
    Settled s t c market risk fund prev riskAfter
      (add (amount prev) (acc prev).rate (seconds (config fund) start (int risk 205 8))) := by
  have present : (acc prev).seq ≠ 0 := by
    intro zero
    rw [zero,UInt64.toNat_zero] at nonzero
    omega
  have valid := (FundInterval.host ..).mp closed.due.2.1
  have admission := valid.1
  rw [FundInterval.Admitted,ite_eq_right present] at admission
  exact ⟨by rw [← accepted];exact admission.1.2.1,by
    unfold FundEpoch.total at closed
    rw [BankHeldInterval.total nonzero accepted] at closed
    exact closed⟩

theorem last (h : Sampler s p xs len e keys) (cfg : Configured s p xs len) (n : xs.length = 8)
    (ok : Fund.entry p s = .ok () t) (later : BankFundRuntime.Finalizer u q ys size e' keys')
    (bound : BankFundRuntime.Configured u q ys size) (count : ys.length ≠ 8)
    (handoff : (row u q ys 4).data = (row t p xs 7).data)
    (second : Fund.entry q u = .ok () v) :
    let risk := row u q ys 2
    let fund := row u q ys 3
    let dt := seconds (config fund) e.clock.time (int risk 205 8)
    e.clock.time + dt ≤ int risk 205 8 ∧ dt ≤ (config fund).hold ∧
    Settled u v e'.clock (row u q ys 1) risk fund (row u q ys 4) (row v q ys 2)
      (add (amount (row t p xs 7)) (acc (row t p xs 7)).rate dt) := by
  have first := (applied h cfg n ok).1
  have same : acc (row u q ys 4) = acc (row t p xs 7) := by simp only [acc,word,int,handoff]
  have closed := settled later bound count second
  obtain ⟨le,final⟩ := held (by rw [same];have := first.next;omega)
    (by rw [same];exact first.accepted) closed (start := e.clock.time)
  have limit := bounded (config (row u q ys 3)) le
  unfold amount at final
  rw [same] at final
  exact ⟨limit.1,limit.2,final⟩

end Program.BankCloseHold
