import CollectDistribution
import CollectHandoff

namespace Program.CollectBridge
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows
open CollectPrefix
open ObserveTime
open CollectReset
open CashAccountsRead
open CollectAllocate
open CollectBoot CollectBudgetPass CollectBefore
open CollectCharge CollectDistribution

/-! The same prefix identifies the host entry, the prepared memory
cell, and the next debit. No guessed rounded balance enters this step. -/
variable {b : Book} {s t u v : SvmState} {p : Slots} {amount count : Ptr}
    {xs ys : List Row} {x : Row} {a : Int} {payments : List Collection}

theorem initial (h : Occupied s p b count)
    (pre : Before s t u p b amount xs a payments) : CollectDebit.Paid u b.ctx 0 := by
  obtain ⟨_,ticks,charged,_⟩ := CollectHandoff.fixed pre h
  exact ⟨ticks,by rw [charged];rfl⟩

theorem exact (pre : Before s t u p b amount (xs ++ x :: ys) a payments) :
    let all := xs ++ x :: ys
    let total := (debt all).toNat
    let prior := (debt xs).toNat
    SlotData u (cell b xs.length) x ∧
    value u (cell b xs.length + 48) = (due x).toNat ∧
    value u (b.ctx+80) = total ∧
    Budget total prior (due x).toNat ∧ billed total ≤ (word b.m 83).toNat ∧
    payments[xs.length]? = some (paymentAt total prior x) := by
  obtain ⟨_,_,ok,mem⟩ := pre
  obtain ⟨_,_,_,cap,order,valid,_,_,eq⟩ := Portfolio.admission.mp ok.2
  have sums := CollectPortfolio.admission cap order valid mem.sums
  have found : (xs ++ x :: ys)[xs.length]? = some x := by simp
  have data := mem.data _ _ found
  obtain ⟨lo,hi,_⟩ := CollectContribution.bounds (valid x (by simp))
  have read : value u (cell b xs.length+48) = (due x).toNat := by
    rw [data.debt,pack,Int.emod_eq_of_lt lo (by omega)]
  have total := sums.due
  have limit := (Portfolio.funded ok.2).1
  obtain ⟨_,hr,pos,_,_,_,_,cash,_⟩ := Portfolio.admission.mp ok.2
  have k := (CollectCeiling.whole (debt (xs ++ x :: ys)).toNat).1
  rw [Int.toNat_of_nonneg (nonnegative _)] at k
  have le : billed (debt (xs ++ x :: ys)).toNat ≤ (word b.m 83).toNat := by unfold billed;omega
  exact ⟨data,read,by omega,part ok.2,le,eq ▸ item xs x ys⟩

theorem inputs {f : Custody.State} {l : Ptr}
    (pre : Before s t u p b amount (xs ++ x :: ys) a payments)
    (row : value v (cell b xs.length + 48) = value u (cell b xs.length + 48))
    (total : value v (b.ctx+80) = value u (b.ctx+80))
    (paid : CollectDebit.Paid v b.ctx (debt xs).toNat)
    (ledger : CollectFunding.Allocation v l f (debt xs).toNat)
    (backed : Custody.backed f = true) (cash : f.cash = word b.m 83) (pos : 0 < due x) :
    CollectQuote.Inputs v b.ctx (cell b xs.length) l
      (debt (xs ++ x :: ys)).toNat (debt xs).toNat (due x).toNat f := by
  obtain ⟨_,d,tot,budget,limit,_⟩ := CollectBridge.exact pre
  exact ⟨row.trans d,total.trans tot,paid,ledger,backed,by rw [cash];exact limit,budget,by omega⟩

end Program.CollectBridge
