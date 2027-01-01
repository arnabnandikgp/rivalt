import CohortCloseCreateRule

namespace Program.CohortCloseCreatePaid
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CohortCloseCreateRule
open MarketReservesRule (price vacant)
open MarketReservesPay (Valid)
open CreateBank (funds)
variable {s u v : SvmState} {rt : StartRule.Runtime}
variable {q : Slots} {b : Roles} {msg : Bytes} {rb gb : UInt8}

variable (bank : Bank s q rt msg b) (ok : Valid b.payer b.sys)
include bank ok

theorem applied (one : receipt q s = .ok rb u) (two : progress q u = .ok gb v) :
    Permit rt msg b rb gb ∧ Paid s u v q rt b := by
  obtain ⟨⟨hit,empty,enough⟩,p⟩ := CohortCloseCreateFirst.applied bank.first ok one
  rw [progress,CohortCloseCreateSeeds.secondStep] at two
  obtain ⟨⟨found,vacant,can⟩,g⟩ := MarketReservesFind.applied (bank.second rb u one) ok two
  have debit : funds u q.payer = funds s q.payer - price rt b.receipt 370 :=
    (PrefundBank.balances p.1 enough).1
  have debit2 : funds v q.payer = funds u q.payer - price rt b.progress 103 :=
    (PrefundBank.balances g.1 can).1
  change price rt b.receipt 370 ≤ funds s q.payer at enough
  change price rt b.progress 103 ≤ funds u q.payer at can
  have initial := bank.balance
  unfold Permit total
  exact ⟨⟨hit,found,empty,vacant,by omega⟩,p,g,by unfold total;omega⟩

theorem possible (permit : Permit rt msg b rb gb) :
    ∃ u v, receipt q s = .ok rb u ∧ progress q u = .ok gb v := by
  obtain ⟨hit,found,empty,vacant,enough⟩ := permit
  rw [total,← bank.balance] at enough
  have cost1 : price rt b.receipt 370 ≤ funds s q.payer := by omega
  obtain ⟨u,one⟩ := CohortCloseCreateFirst.possible bank.first ok ⟨hit,empty,cost1⟩
  have paid := (CohortCloseCreateFirst.applied bank.first ok one).2
  have debit : funds u q.payer = funds s q.payer - price rt b.receipt 370 :=
    (PrefundBank.balances paid.1 cost1).1
  have cost2 : price rt b.progress 103 ≤ funds u q.payer := by omega
  obtain ⟨v,two⟩ := MarketReservesFind.possible (bank.second rb u one) ok ⟨found,vacant,cost2⟩
  exact ⟨u,v,one,by rw [progress,CohortCloseCreateSeeds.secondStep];exact two⟩

end Program.CohortCloseCreatePaid
