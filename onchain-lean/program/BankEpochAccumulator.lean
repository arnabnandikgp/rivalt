import BankEpochBook

namespace Program.BankEpochAccumulator
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority BankSampleRuntime
open BankSampleInterval BankHeldInterval BankCloseValue FundingWire
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {keys keys' : Nat → Key} {x f prev risk fund : Raw}
    {sched : Epoch.Schedule} {start stop finish : Int}
open BankEpochBook
variable {points : List Point} {point : Point} {time : Int}

/- Read only the accumulator fields used by the integral. The sequence
identifies the number of accepted samples since the most recent reset. -/
def Represents (cfg : Epoch.Schedule) (beginTime : Int) (record : Raw)
    (history : List Point) :=
  (acc record).seq.toNat = history.length ∧
  match history with
  | [] => True
  | sample :: earlier =>
    (acc record).accepted = sample.time ∧ (acc record).rate = sample.rate ∧
    ordered beginTime earlier sample.time ∧ amount record = measure cfg earlier sample.time

theorem empty (cfg : Epoch.Schedule) (beginTime : Int) (zero : (acc x).seq = 0) :
    Represents cfg beginTime x [] := by simp [Represents,zero]

theorem transfer (h : Represents sched start x points) (same : prev.data = x.data) :
    Represents sched start prev points := by
  simpa only [Represents,amount,acc,word,int,same] using h

theorem read (h : Represents sched start x points) (untilTime : Int) :
    FundInterval.total sched untilTime (acc x) = measure sched points untilTime := by
  cases points with
  | nil =>
    have zero : (acc x).seq = 0 := UInt64.toNat_inj.mp h.1
    rw [FundInterval.total,ite_eq_left zero,BankEpochBook.measure]
  | cons point earlier =>
    obtain ⟨n,accepted,rate,_,data⟩ := h
    rw [List.length_cons] at n
    rw [BankHeldInterval.total (by omega) accepted,BankEpochBook.measure,data,rate]

theorem order (h : Represents sched start x points)
    (timeOk : start ≤ time) (after : (acc x).seq = 0 ∨ (acc x).accepted < time) :
    ordered start points time := by
  cases points with
  | nil => exact timeOk
  | cons point earlier =>
    obtain ⟨n,accepted,_,prior,_⟩ := h
    rw [List.length_cons] at n
    have yes := after.resolve_left (by intro bad;rw [bad,UInt64.toNat_zero] at n;omega)
    rw [accepted] at yes
    exact ⟨yes,prior⟩

theorem append (h : Represents (config f) start x points) (step : Applied x prev f time)
    (timeOk : start ≤ time) (after : (acc x).seq = 0 ∨ (acc x).accepted < time) :
    Represents (config f) start prev (⟨time,(acc prev).rate⟩ :: points) := by
  exact ⟨by rw [step.next,h.1,List.length_cons],step.accepted,rfl,order h timeOk after,
    step.measured.trans (read h time)⟩

end Program.BankEpochAccumulator
