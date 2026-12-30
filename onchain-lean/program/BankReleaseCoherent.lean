import BankReleaseMigrate

namespace Program.BankReleaseCoherent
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

/-- Facts about the initial index only. The caller can supply arbitrary
keys and omit any page. A matching live entry must include this position
in its count and cash totals. A distinct insertion starts in range. -/
def originalMember (a : Accounts) := Venue.Tick.contribution (Venue.Release.leg a.pos)
  (word a.pos 45).toNat (Wire.read a.pos.data 149 8)

structure Consistent (e : Governance.Env) (a : Accounts) (tail : List Raw) : Prop where
  assigned : ∀ loc raw c, Venue.Tick.find e a.risk (TickRule.shard a.exec) loc tail = some (raw,c) →
    field a.exec 81 27 = Venue.Tick.location loc (TickRule.generation a.exec) →
    c.generation = TickRule.generation a.exec → 0 < c.count →
    ∃ ms, TickRemainder.Funds c (originalMember a :: ms)
  envelope : ∀ raw ∈ tail, ∀ (loc : Venue.Tick.Location),
    TickHeader.accepts e raw a.risk (TickRule.shard a.exec) loc → loc.offset < 64 →
    Venue.Tick.envelope (TickCell.entry raw loc.offset) = true

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
    (live : Active (rows s p xs) v)
    (route : Route s u z fin p xs ctx e addr v left priorKey page oldRaw raw oldAcc acc mid dst)
include h start live route


theorem context (ok : Consistent e (rows s p xs) (witnesses s p xs)) :
    TickAgreement.Context e (rows s p xs).risk (rows s p xs).exec (witnesses s p xs)
      (originSite s p xs e addr keys v left oldRaw) (destinationSite s p xs e addr keys v left raw)
      (word (rows s p xs).risk 56) := by
  have indexed := BankReleaseRecord.indexed h start live oldRaw raw
  obtain ⟨first,occ,valid⟩ := BankReleaseDirectory.previous h start live route
  have second := BankReleaseDirectory.destination h start live route
  refine ⟨indexed,first,second,fun eq => congrArg (BankReleaseLocator.ptr p xs keys) eq,
    occ,valid,?_,fun _ => ok.envelope _ (RiskWire.lookup_bound second.lookup).1 _ second.header second.off⟩
  intro _
  have found := TickDirectory.found first occ
  obtain ⟨c,hit,_,gen,count⟩ := route.oldPage.prior
  have cell := (Prod.mk.inj (Option.some.inj (hit.symm.trans found))).2
  subst c
  have included := ok.assigned _ _ _ found indexed.location gen count
  have eq : (originSite s p xs e addr keys v left oldRaw).x = originalMember (rows s p xs) := by
    exact congrArg (fun l => Venue.Tick.contribution l (word (rows s p xs).pos 45).toNat
      (Wire.read (rows s p xs).pos.data 149 8)) (BankReleaseRow.leg start.pass.prep.loaded)
  rw [eq]
  exact included

end Program.BankReleaseCoherent
