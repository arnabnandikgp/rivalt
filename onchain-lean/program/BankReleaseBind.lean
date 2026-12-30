import BankReleaseCoherent

namespace Program.BankReleaseBind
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

open BankReleasePageSlot

open BankReleasePointers
open TickDirectory (Resolved)
variable {src dest : Site} {risk : Raw} {shard : Nat}

open BankReleaseDirectory (originSite destinationSite)
open BankReleaseLocation (Matches)

open WideMemory (value)
variable {cash fraction : Ptr} {leg : Rivalt.Risk.Leg} {mbr : Venue.Tick.Member}

open BankReleaseMark (Mark)

open BankReleaseImages (oldMark)

open BankReleaseBodies
variable {name : Key}

open BankReleasePhysical (Page)

open ReleaseBranch (Mode)
open BankReleaseCoherent (Consistent)

def modeAt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (addr : RiskWire.Keys) (keys : Nat → Key) (v : Portfolio.Row) (left : Ptr)
    (oldRaw raw : Raw) : Mode :=
  .indexed (originSite s p xs e addr keys v left oldRaw)
    (destinationSite s p xs e addr keys v left raw) (word (rows s p xs).risk 56)

theorem visited (one : Resolved e risk shard tail src) (two : Resolved e risk shard tail dest)
    (view : CollectView.View fin ctx tail [addr.state,addr.risk,src.raw.account.key,dest.raw.account.key])
    (cap : Ptr) : CollectView.View fin ctx tail
      (ReleaseCollectRow.riskKeys addr (ReleaseReorder.names (.indexed src dest cap))) := by
  apply BankReleaseCursor.names view
  intro k
  simp only [ReleaseCollectRow.riskKeys,ReleaseReorder.names]
  split
  · rename_i eq
    have hit := one.key
    rw [eq,two.key] at hit
    rw [Option.some.inj hit]
    simp
  · rfl

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
    (live : Active (rows s p xs) v)
    (route : Route s u z fin p xs ctx e addr v left priorKey page oldRaw raw oldAcc acc mid dst)
include h start live route


theorem distinct :
    ReleaseReorder.different addr.settlement (modeAt s p xs e addr keys v left oldRaw raw) := by
  have old := (BankReleaseDirectory.previous h start live route).1
  have next := BankReleaseDirectory.destination h start live route
  have apart (site : Site) (resolved : Resolved e (rows s p xs).risk
      (TickRule.shard (rows s p xs).exec) (witnesses s p xs) site) :
      addr.settlement ≠ site.raw.account.key := by
    intro eq
    have sel := resolved.lookup
    rw [← eq] at sel
    have sz := BankReleaseLookup.width h.canonical start.ready.2.2.1 (h.header start.ready).settlement sel
    rw [resolved.size] at sz
    contradiction
  exact ⟨apart _ old,apart _ next⟩

theorem separate (pool : Raw) (sel : RiskWire.lookup (witnesses s p xs) addr.settlement = some pool) :
    ReleaseFlow.clear (BankReleaseLocator.ptr p xs keys addr.settlement)
      (modeAt s p xs e addr keys v left oldRaw raw) := by
  have old := (BankReleaseDirectory.previous h start live route).1
  have next := BankReleaseDirectory.destination h start live route
  have sz := BankReleaseLookup.width h.canonical start.ready.2.2.1 (h.header start.ready).settlement sel
  have dis := distinct h start live route
  have one := BankReleaseLocator.apart h.toRuntimePages start sel old.lookup dis.1
  have two := BankReleaseLocator.apart h.toRuntimePages start sel next.lookup dis.2
  rw [sz,old.size] at one
  rw [sz,next.size] at two
  exact ⟨one,two⟩

theorem members (ok : Consistent e (rows s p xs) (witnesses s p xs)) :
    Members s fin p xs len ctx e addr v left (modeAt s p xs e addr keys v left oldRaw raw) := by
  obtain ⟨first,second⟩ := BankReleasePhysical.images h start live route
  have ctxOk := BankReleaseCoherent.context h start live route ok
  have view := BankReleaseCursor.active h.toRuntimePages start route
  rw [← (RiskWire.lookup_bound route.oldPage.selected).2,
    ← (RiskWire.lookup_bound route.nextPage.selected).2] at view
  exact ⟨⟨live.1,rfl,rfl,first.afterLedger,second.afterLedger,
    BankReleaseMigrate.liveInput h start live route ctxOk⟩,
    visited ctxOk.old ctxOk.dest view _,distinct h start live route⟩

theorem input (ok : Consistent e (rows s p xs) (witnesses s p xs)) :
    BankReleaseReady.Input s fin p xs len ctx e addr v left
      (modeAt s p xs e addr keys v left oldRaw raw) :=
  BankReleaseReady.build h start (members h start live route ok) (separate h start live route)

end Program.BankReleaseBind
