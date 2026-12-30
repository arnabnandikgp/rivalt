import LaneCashBank

namespace Program.LaneCashInvoice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashPlan (AccountsPaid out pay)
open CollectPoolLocator (Layout)
open LaneCashWire (Accounts money)
open Governance (Env)
open LaneCashLocate (Services)
open Portfolio (due)
open LaneCashBank (Bank Result)
variable {s t : SvmState} {l ctx ip : Ptr} {pool : Raw} {z : AccountsPaid} {D : Layout}
    {rows : List Raw} {used : List Key} {seq : Ptr} {e : Env} {ac : Accounts} {lk pk : Key}
    {market : UInt32} {x : Portfolio.Row} {y : LaneCashMove.Funds} {pair : Option AccountsPaid}
    {older : List Key}

def Provider (s : SvmState) (ctx ip : Ptr) (rows : List Raw) (used : List Key)
    (e : Env) (ac : Accounts) :=
  ∃ lk pk market, Services s ctx (ip+53) rows used e ac lk pk market

theorem decision (bank : Bank D s ctx rows (used ++ older))
    (bill : LaneCashReads.Bill s ctx (due x).toNat (money ac).fraction)
    (svc : 0 < (due x).toNat → Provider s ctx ip rows (used ++ older) e ac)
    (y : LaneCashMove.Funds) :
    (∃ pair t seq, pay e ac rows (due x).toNat = some pair ∧
      LaneCashPool.post ctx ip s = .ok seq t ∧
      Result D s t ctx rows (out ac x y pair used) older seq) ∨
    (pay e ac rows (due x).toNat = none ∧
      ∃ code t, LaneCashPool.post ctx ip s = .err code t ∧ traceOf t = traceOf s) := by
  by_cases zero : (due x).toNat = 0
  · rw [zero] at bill
    obtain ⟨ok,op⟩ := LaneCashPay.zero bill e ac rows ip
    exact Or.inl ⟨none,s,0,by rw [zero,ok],op,LaneCashBank.idle bank ac x y⟩
  have pos := Nat.pos_of_ne_zero zero
  obtain ⟨lk,pk,market,service⟩ := svc pos
  rcases LaneCashPay.decision pos bill service bank.atPtr bank.sz bank.low with
      ⟨z,t,seq,ok,op,rc⟩|no
  · have load : LaneCashPlan.load e ac rows = some (z.ledger,z.pool) := by
      obtain ⟨l,pool,v,step,_,eq⟩ := (LaneCashSelection.debt pos).mp ok
      cases eq
      exact step
    exact Or.inl ⟨some z,t,seq,ok,op,LaneCashBank.paid bank service load rc x y⟩
  · exact Or.inr no

end Program.LaneCashInvoice
