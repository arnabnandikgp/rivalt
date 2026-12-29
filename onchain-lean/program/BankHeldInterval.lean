import BankSampleInterval

namespace Program.BankHeldInterval
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleForm BankSampleRuntime
open BankSampleDecision BankSampleProgress FundSampleData FundSampleHost FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {post x a f : Raw} {ix : Bytes}
    {now seq : UInt64} {price : Epoch.Quotient} {y : Int × Nat}
open BankSampleInterval
variable {prior next : Raw} {start stop finish : Int}

/- The receiving instruction reads the schedule. If the schedule is
unchanged, both ends of the interval use the same hold limit. -/
def seconds (cfg : Epoch.Schedule) (start stop : Int) :=
  min (stop-start).toNat cfg.hold

def add (before : Int × Nat) (rate : Int) (dt : Nat) :=
  (before.1 + rate * dt, before.2 + dt)

theorem bounded (cfg : Epoch.Schedule) (ordered : start ≤ stop) :
    start + seconds cfg start stop ≤ stop ∧ seconds cfg start stop ≤ cfg.hold := by
  unfold seconds
  omega

theorem total {cfg : Epoch.Schedule} (nonzero : (acc x).seq.toNat > 0)
    (accepted : (acc x).accepted = start) :
    FundInterval.total cfg stop (acc x) = add (amount x) (acc x).rate (seconds cfg start stop) := by
  have present : (acc x).seq ≠ 0 := by
    intro zero
    rw [zero,UInt64.toNat_zero] at nonzero
    omega
  rw [FundInterval.total,ite_eq_right present]
  unfold FundInterval.dt
  rw [accepted]
  rfl

theorem between {firstCfg : Raw} (first : Applied prior x firstCfg start)
    (handoff : next.data = x.data) (second : Applied next post f stop) :
    amount post = add (amount x) (acc x).rate (seconds (config f) start stop) := by
  have same : acc next = acc x := by simp only [acc,word,int,handoff]
  rw [second.measured,same]
  exact total (by have := first.next;omega) first.accepted

theorem samples (h : Sampler s p xs len e keys) (cfg : Configured s p xs len) (n : xs.length = 8)
    (ok : Fund.entry p s = .ok () t) (later : Sampler u q ys size e' keys')
    (bound : Configured u q ys size) (count : ys.length = 8)
    (handoff : (row u q ys 7).data = (row t p xs 7).data)
    (second : Fund.entry q u = .ok () v) :
    let dt := seconds (config (row u q ys 6)) e.clock.time e'.clock.time
    e.clock.time + dt ≤ e'.clock.time ∧ dt ≤ (config (row u q ys 6)).hold ∧
      amount (row v q ys 7) = add (amount (row t p xs 7)) (acc (row t p xs 7)).rate dt := by
  have advance := BankSamplePair.advances h cfg n ok later bound count handoff second
  have le := bounded (config (row u q ys 6)) (Int.le_of_lt advance.acceptance)
  exact ⟨le.1,le.2,between (applied h cfg n ok).1 handoff (applied later bound count second).1⟩

end Program.BankHeldInterval
