import LaneCashPointers

namespace Program.LaneCashServices
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashOracle (mid names row)
open LaneCashInspect (Selected)
open LaneCashSnapshot (Canonical)
open LaneCashSite (Site)
open LaneCashWindow (Window)
open LaneCashProvision (Original)
open LaneCashBank (Bank)
open LaneCashWithdraw (Addresses)
open Governance (Env)
open CollectPoolLocator (Layout)
open CollectSelected (Found)
open LaneCashTerms (Reads)
open LaneCashPointers (Pointers)
open LaneCashRelease (Execution)
open LaneCashDebit (debit)
variable {s t u : SvmState} {ctx ip m r l b n keyPtr : Ptr} {e : Env} {a : Accounts}
    {rows : List Raw} {older : List Key} {st price : Raw} {keys : RiskWire.Keys} {f : Found}
    {D : Layout} {req : Request} {v : SvmState} {y : LaneCashMove.Funds}

def Calls (s : SvmState) (ctx m ip l b n : Ptr) (e : Env) (a : Accounts) :=
  ∀ t u cash free, LaneCashFree.check ctx m ip l b n s = .ok (cash,free) t →
    debit ctx m ip cash free t = .ok () u →
    0 < WideMemory.value u (ctx+208) →
    ∃ lk pk, LaneCashKeys.Keys e a lk pk (mid a) ∧
      LaneCashDerive.address u ctx = some lk ∧
      ∀ v, CollectView.Effect u v ctx 96 → CollectShard.Derived v ctx (ip+53) pk

theorem addresses (sel : Selected s t ctx ip rows older e a keys f st price)
    (original : Original D t ctx m ip r keyPtr a) (ptrs : Pointers s ctx m ip)
    (calls : Calls s ctx m ip l b n e a) :
    Addresses D s t ctx m ip l b r keyPtr n a rows (row a price) (names keys) older e := by
  intro u v y check op outcome write before bank pos
  have more : 0 < WideMemory.value v (ctx+208) := by rw [before.bill.due];exact pos
  obtain ⟨lk,pk,keys,ledger,shard⟩ := calls u v _ _ check op more
  have links := LaneCashPointers.moved sel original ptrs outcome write before
  exact ⟨lk,pk,_,bank.view,links,Nat.le_trans (by decide) before.room,keys,ledger,shard⟩

theorem decision (site : Site s ctx ip rows older e a keys) (canonical : Canonical rows keys)
    (room : 800 ≤ s.stackSp.toNat) (bank : Bank D s ctx rows older) (window : Window D rows)
    (original : Original D s ctx m ip r keyPtr a) (reads : Reads s ctx ip l b a)
    (ptrs : Pointers s ctx m ip) (calls : Calls s ctx m ip l b n e a)
    (dir : req.into = false) (amount : req.amount = n.toNat) :
    Execution D s ctx m ip l b r n a rows older e req :=
  LaneCashRelease.decision site canonical room bank window original reads
    (fun _ _ _ _ sel => addresses sel (LaneCashRelease.carry sel original room) ptrs calls)
    dir amount

end Program.LaneCashServices
