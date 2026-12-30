import BankCloseHold

namespace Program.BankEpochBook
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleRuntime
open BankSampleInterval BankHeldInterval BankCloseValue FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {x f prev risk fund : Raw}
    {sched : Epoch.Schedule} {start stop finish : Int}

/- A single epoch, newest accepted sample first. Each interval ends at
the next acceptance or deadline. There is no rate before the first sample.
Track uncovered seconds separately, including the gap before that sample. -/
structure Point where
  time : Int
  rate : Int

def measure (cfg : Epoch.Schedule) : List Point → Int → Int × Nat
  | [], _ => (0,0)
  | sample :: earlier, untilTime =>
    add (measure cfg earlier sample.time) sample.rate (seconds cfg sample.time untilTime)

def missed (cfg : Epoch.Schedule) (beginTime : Int) : List Point → Int → Nat
  | [], untilTime => (untilTime - beginTime).toNat
  | sample :: earlier, untilTime =>
    missed cfg beginTime earlier sample.time + ((untilTime - sample.time).toNat - cfg.hold)

def ordered (beginTime : Int) : List Point → Int → Prop
  | [], untilTime => beginTime ≤ untilTime
  | sample :: earlier, untilTime =>
    sample.time < untilTime ∧ ordered beginTime earlier sample.time

variable {points : List Point}

theorem partition (cfg : Epoch.Schedule) (order : ordered start points finish) :
    start + (measure cfg points finish).2 + missed cfg start points finish = finish := by
  induction points generalizing finish with
  | nil =>
    simp only [ordered] at order
    simp only [measure,missed]
    omega
  | cons point earlier ih =>
    rw [ordered] at order
    have step := ih order.2
    rw [measure,missed]
    simp only [add,seconds]
    have := order.1
    omega

theorem disjoint (cfg : Epoch.Schedule) {point : Point} (h : ordered start (point :: points) finish) :
    point.time + seconds cfg point.time finish ≤ finish ∧
      (measure cfg (point :: points) finish).2 ≤ (finish - start).toNat := by
  have exactTime := partition cfg h
  rw [ordered] at h
  exact ⟨(bounded cfg (Int.le_of_lt h.1)).1,by omega⟩

end Program.BankEpochBook
