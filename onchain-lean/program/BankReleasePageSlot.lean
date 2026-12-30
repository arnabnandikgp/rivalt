import BankReleaseDecision

namespace Program.BankReleasePageSlot
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare BankReleaseMember BankReleaseClass BankReleaseWitness
open BankReleaseAt BankReleaseSnapshot BankReleaseNewVisit BankReleaseArrive BankReleaseFunded
open BankReleaseReady (planAt Members)
open BankReleaseLocator (ledger)
open TickMemberRead
open TickPath (Site)
open TickOldCell (saved)
open TickLocationImage (locationBytes)
open BankReleaseLive (location)
open scoped Classical
variable {ctx left right rec member acc oldAcc ptr : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {z fin mid dst : SvmState} {tail : List Raw} {visits : List Key}
    {priorKey page : Key} {raw oldRaw : Raw} {loc : Venue.Tick.Location}

theorem header {buf pid : Ptr} (op : TickSelect.header rec member buf pid acc s = .ok ptr post) :
    ptr = AccountView.dataPtr acc := by
  simp only [TickSelect.header,bind_ok_iff,OwnerContext.one,pure_ok_iff] at op
  grind

theorem select {locate : Key → Ptr} {record risk : Raw}
    (visit : TickVisit.Inputs s ctx rec member e record risk loc tail visits page)
    (table : CollectPoolLocator.Located locate (s.readU64 (ctx+152)) tail)
    (sel : RiskWire.lookup tail page = some raw) (win : BankReleasePrior.Window s raw)
    (op : Tick.page ctx rec member s = .ok ptr post) :
    ptr = locate page := by
  have hi := visit.view.hi
  have lo := visit.view.lo
  obtain ⟨t,found,fr,key,_⟩ := TickAddress.returned visit.room lo (by omega) visit.key
  have view := CollectView.advance visit.view fr
  have proof := TickSelect.page found
    (show CollectLookup.Readable t ctx _ tail page from
      ⟨key,CollectTable.entries view.tab,view.size,view.cap,by omega⟩)
  rw [sel] at proof
  obtain ⟨i,acc,_,item,_,skip,check,_⟩ := proof
  have cursor := CollectPoolLocator.readCursor visit.view fr
  have eq := CollectPoolLocator.index view.tab
    (show CollectPoolLocator.Located locate (t.readU64 (ctx+152)) tail by rw [cursor];exact table)
    item skip
  rw [(RiskWire.lookup_bound sel).2] at eq
  obtain ⟨p,run,im⟩ := CollectTable.read view.tab item
  rw [skip] at run
  cases run
  have before := CollectTable.moved (t := s)
    (fun j high => ((CollectView.same fr ctx).above lo hi j high).symm) im
  rw [check (win.2 acc before)] at op
  exact (header op).trans eq.symm

theorem oldStep (input : Member u p xs ctx a v)
    (ok : Allowed a v) (live : Active a v) (made : make p xs ctx a u = .ok () mid)
    (op : old p xs ctx u = .ok () z) :
    ∃ t, Tick.page ctx (recAt p xs) (ctx+240) (saved mid ctx (recAt p xs)) =
      .ok (z.readU64 (ctx+416)) t := by
  unfold old at op
  have gate := TickPriorPage.prior input.inputs made ((current input).mpr ok.2.2) live
  have hdr : TickPriorPage.matchesRecord mid (recAt p xs) (location a v) :=
    Classical.byContradiction (fun no => by rw [gate.2 no] at op;contradiction)
  rw [gate.1 hdr,TickPriorPage.cell] at op
  obtain ⟨ptr,t,_,_,run,_,_,_,eq⟩ := op
  rw [eq,SvmState.readU64_writeU64_same]
  exact ⟨t,run⟩

end Program.BankReleasePageSlot
