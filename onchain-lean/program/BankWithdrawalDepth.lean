import BankWithdrawalLogs

namespace Program.BankWithdrawalDepth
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
open CollectBefore CollectPortfolioEnd CollectPayEnd

theorem budget {q : CashWire.Input}
    (occ : Occupied s x book cnt)
    (ready : RowsReady s x book q)
    (call : CashRoute.portfolio x q.amount cnt s = .ok () post) :
    Aligned s post ∧ post.stackSp.toNat ≤ s.stackSp.toNat ∧
      s.stackSp.toNat ≤ post.stackSp.toNat + 1440 + (304+368) * positions book := by
  obtain ⟨b,eq,start,init⟩ := CollectBefore.entry occ q.amount
  rw [eq,CollectCross.split,bind_ok_iff] at call
  obtain ⟨_,u,guard,rest⟩ := call
  obtain ⟨mode,same⟩ := (CollectCross.checked init u).mp guard
  subst u
  rw [bind_ok_iff] at rest
  obtain ⟨available,t,pass,last⟩ := rest
  have align := BankWithdrawalPass.first init pass
  obtain ⟨rs,v,cs,ok,rfl,mem⟩ := CollectBudgetPass.committed init pass
  rw [CollectBefore.size occ.inputs] at ok mem
  have spec := CollectPortfolioEnd.plan occ ready (t := b) (u := t) ⟨start,mode,ok,mem⟩
  obtain ⟨out,done,_⟩ := (CollectPayPaid.decision spec).mp ⟨_,last⟩
  have cost := (CollectPayPaid.receipt spec last done).2.2.2
  rw [CollectPayEnd.hostEq spec] at done
  have logs := BankWithdrawalLogs.sweep spec.ready done
  change out.logs.length ≤ 0 + rs.length at logs
  have first := start.frame.level
  have lower := mem.depth
  have upper := mem.below
  have bound := ok.1.size
  unfold Aligned at *
  exact ⟨by omega,by omega,by omega⟩

end Program.BankWithdrawalDepth
