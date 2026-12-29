import BankWithdrawalPass

namespace Program.BankWithdrawalLogs
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open CollectGroup CollectPrefix CollectRows CollectSite CollectPortfolio
variable {book : Book} {base v : SvmState} {size : Nat} {cnt value : Ptr}
open BankWithdrawalAlign
open Portfolio
variable {e : Governance.Env} {dir : RiskWire.Directory} {c : CashAccounts.Context}
    {ctx a l row : Ptr} {total prior : Nat} {f : Custody.State} {rs : List Row}
    {st out : Cross.Stage} {addresses : RiskWire.Keys} {z : Row}

theorem single (h : CollectPair.Inputs s ctx a row l e c st addresses i z total prior f)
    (op : CollectPair.source s ctx a row l i = .ok () t)
    (ok : CollectPair.host e c st addresses z total prior = some out) :
    out.logs.length ≤ st.logs.length + 1 := by
  rcases h with h|⟨_,h⟩
  · rw [CollectPair.host,CollectShardHost.free (CollectDistribution.empty total prior z h.empty).1] at ok
    cases ok
    exact Nat.le_succ _
  obtain ⟨_,_,_,_,_,eq,_⟩ := CollectRowFinal.receipt h ok op
  rw [← eq]
  simp [CollectShardHost.stage]

theorem sweep (h : CollectSweep.Ready ctx a l e dir c f total s st row i prior rs)
    (ok : CollectSeries.run e dir c st i total prior rs = some out) :
    out.logs.length ≤ st.logs.length + rs.length := by
  induction rs generalizing s st row i prior with
  | nil =>
    rw [CollectSeries.empty] at ok
    cases ok
    exact Nat.le_refl _
  | cons z rs ih =>
    obtain ⟨keys,lookup,data,more⟩ := h
    rw [CollectSeries.next lookup,Option.bind_eq_some_iff] at ok
    obtain ⟨mid,credit,rest⟩ := ok
    obtain ⟨u,op⟩ := (CollectPair.agrees data).mpr ⟨mid,credit⟩
    have head := single data op credit
    have tail := ih (more _ _ op credit) rest
    simp only [CollectSeries.project] at tail
    rw [List.length_cons]
    omega

end Program.BankWithdrawalLogs
