import BankWithdrawalAlign

namespace Program.BankWithdrawalPass
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open CollectGroup CollectPrefix CollectRows CollectSite CollectPortfolio
variable {book : Book} {base v : SvmState} {size : Nat} {cnt value : Ptr}
open BankWithdrawalAlign

theorem batch (h : Initial book base cnt.toNat)
    (limit : i+4 ≤ 16) (init : Built book base (min cnt.toNat i) s)
    (ok : CollectPass.group book cnt i s = .ok () t) :
    Aligned s t ∧ Built book base (min cnt.toNat (i+4)) t := by
  refine ⟨?_,((CollectPass.batch h limit init).committed ok).2⟩
  rw [CollectPass.group,CollectGroup.four _ _ _ _ _ (by omega)] at ok
  exact BankWithdrawalAlign.segment h limit init ok

theorem checked (h : Initial book base cnt.toNat)
    (ok : CollectPass.plan book.ctx book.p cnt base = .ok () t) : Aligned base t := by
  have start : Built book base (min cnt.toNat 0) base := by simpa using CollectPrefix.initial h
  simp only [CollectPass.parts book cnt,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,a,v,b,y,c,d⟩ := ok
  obtain ⟨l1,b1⟩ := batch h (by decide) start a
  obtain ⟨l2,b2⟩ := batch h (by decide) b1 b
  obtain ⟨l3,b3⟩ := batch h (by decide) b2 c
  have l4 := (batch h (by decide) b3 d).1
  exact Eq.trans l4 (Eq.trans l3 (Eq.trans l2 l1))

theorem first (h : Initial book base cnt.toNat)
    (ok : CollectBudgetPass.first book.ctx book.p value cnt base = .ok code t) : Aligned base t := by
  rw [CollectBudgetPass.first,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,hit,rest⟩ := ok
  obtain ⟨_,rows,pre,mem⟩ := (CollectPass.checked h).committed hit
  rw [CollectBudgetPass.decision h.cap pre mem] at rest
  split at rest <;> cases rest
  exact checked h hit

end Program.BankWithdrawalPass
