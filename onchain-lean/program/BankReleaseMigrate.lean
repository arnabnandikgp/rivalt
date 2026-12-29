import BankReleasePhysical

namespace Program.BankReleaseMigrate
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

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
    (live : Active (rows s p xs) v)
    (route : Route s u z fin p xs ctx e addr v left priorKey page oldRaw raw oldAcc acc mid dst)
include h start live route

theorem dispatch :
    TickDispatch.Input fin ctx (riskAt p xs) (word (rows s p xs).risk 56)
      (originSite s p xs e addr keys v left oldRaw)
      (destinationSite s p xs e addr keys v left raw) := by
  obtain ⟨first,second⟩ := BankReleasePhysical.images h start live route
  have layout := BankReleasePlacement.place h start
  have stack := (BankReleaseFrame.bounds h.toRuntimePages start).1
  obtain ⟨oldPtr,newPtr⟩ := BankReleaseBodies.links h start live route
  have lo := start.ready.1.1
  have sh := start.ready.2.2.2.1
  have im := BankReleaseTable.images h.wire h.id lo sh (h.passive sh)
  have low := (BankReleaseRegisters.high h.toRuntimePages start).1
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have before := layout.capLo
  have afterCap := layout.capHi
  have sep := layout.ledger
  have room := first.afterLedger
  refine ⟨BankReleasePhysical.pair h start live route,?_,oldPtr.1,newPtr.1,first.window,
    second.window,?_,by omega,by omega⟩
  · have header := (computed h start live route).data
    rw [TickLocationImage.locationBytes,List.cons_append,List.cons_append] at header
    exact TickMemberTag.head header
  · exact OwnerRead.wordAt (after im.risk (BankReleaseFrame.bank h.toRuntimePages start)).bytes
      56 (by rw [im.rs];decide)

theorem record :
    TickRecord.Live fin ctx (recAt p xs) (rows s p xs).exec
      (originSite s p xs e addr keys v left oldRaw)
      (destinationSite s p xs e addr keys v left raw) := by
  obtain ⟨first,second⟩ := BankReleasePhysical.images h start live route
  have layout := BankReleasePlacement.place h start
  have lo := start.ready.1.1
  have sh := start.ready.2.2.2.1
  have im := BankReleaseTable.images h.wire h.id lo sh (h.passive sh)
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have bound := (BankReleaseRegisters.high h.toRuntimePages start).2
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have step := layout.ledger
  exact ⟨⟨(after im.exec (BankReleaseFrame.bank h.toRuntimePages start)).bytes,im.es,by omega⟩,
    Nat.le_trans step (Nat.le_trans (Nat.le_add_right _ 76) first.afterLedger),
    Nat.le_trans step (Nat.le_trans (Nat.le_add_right _ 76) second.afterLedger),
    (computed h start live route).data⟩

theorem liveInput
    (c : TickAgreement.Context e (rows s p xs).risk (rows s p xs).exec (witnesses s p xs)
      (originSite s p xs e addr keys v left oldRaw) (destinationSite s p xs e addr keys v left raw)
      (word (rows s p xs).risk 56)) :
    let a := rows s p xs
    ReleaseLive.Input fin ctx (riskAt p xs) (recAt p xs) (word a.risk 56) e a.domain a.risk a.exec
      (witnesses s p xs) (originSite s p xs e addr keys v left oldRaw)
      (destinationSite s p xs e addr keys v left raw) := by
  intro a
  have high := BankReleaseOldView.top h.toPrevious start.pass.prep
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have dest : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have stack := BankReleaseCollection.room h start
  obtain ⟨old,generation⟩ := carried h start live route
  have domain := (BankReleaseReady.metadata (addr := addr) (left := left)
    start.ready start.pass.allowed).2.1
  exact ⟨⟨c,dispatch h start live route,record h start live route,generation⟩,
    by omega,by omega,old.data,domain⟩

end Program.BankReleaseMigrate
