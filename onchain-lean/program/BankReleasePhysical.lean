import BankReleaseBodies

namespace Program.BankReleasePhysical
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

structure Page (fin : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (site : Site) : Prop where
  data : BytesAt fin site.p site.raw.data
  size : site.raw.data.length = 4393
  afterLedger : (ledger p xs).toNat+76 ≤ site.p.toNat
  window : 0x400000000 ≤ site.p.toNat ∧ site.p.toNat + 4393 < 2^64

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem physical (site : Site)
    (ptr : site.p = BankReleaseLocator.ptr p xs keys site.raw.account.key)
    (sel : RiskWire.lookup (witnesses s p xs) site.raw.account.key = some site.raw)
    (size : site.raw.data.length = 4393) : Page fin p xs site := by
  have afterLedger := BankReleaseLocator.afterLedger h.toRuntimePages start sel
  obtain ⟨i,lo,hi,atPtr,read⟩ := BankReleaseLocator.lookup h.toRuntimePages start sel
  have dist := start.ready.2.2.1
  have orig := (BankAlias.distinct h.canonical).mpr dist i hi
  have data := BankWithdrawalSlot.image h.wire hi orig (h.data dist i lo hi)
  have stable := BankWithdrawalSlot.stable h.wire (BankReleaseFrame.bank h.toRuntimePages start)
  have carried := (CollectTable.moved stable data).bytes
  have bounds := BankFundSpace.slot h.wire hi orig
  have low : 0x400000000 ≤ (AccountView.dataPtr (accPtr p xs i)).toNat := data.above
  have off := bounds.data
  have pad := bounds.pad
  have cap := (accPtr p xs (i+1)).toNat_lt
  refine ⟨?_,size,by rw [ptr];exact afterLedger,?_⟩
  · rw [ptr,atPtr,← read]
    exact ⟨carried.fits,carried.data⟩
  · rw [ptr,atPtr];exact ⟨low,by omega⟩

variable (live : Active (rows s p xs) v)
    (route : Route s u z fin p xs ctx e addr v left priorKey page oldRaw raw oldAcc acc mid dst)
include live route

theorem images :
    Page fin p xs (originSite s p xs e addr keys v left oldRaw) ∧
    Page fin p xs (destinationSite s p xs e addr keys v left raw) := by
  have old := (BankReleaseDirectory.previous h start live route).1
  have next := BankReleaseDirectory.destination h start live route
  exact ⟨physical h start _ rfl old.lookup old.size,
    physical h start _ rfl next.lookup next.size⟩

theorem pair :
    TickHandoff.Pair fin (originSite s p xs e addr keys v left oldRaw)
      (destinationSite s p xs e addr keys v left raw) (ctx+240) (ctx+328) := by
  obtain ⟨src,dest⟩ := images h start live route
  have dep := BankReleaseCollection.room h start
  have lo := (BankReleaseFrame.bounds h.toRuntimePages start).1
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have next : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have oldLo := src.window.1
  have newLo := dest.window.1
  refine ⟨BankReleaseDirectory.pages h start live route,?_,?_,by omega,by omega⟩
  · exact BankReleaseMark.real (carried h start live route).1 src.data src.size
      (by omega) (by omega) (by omega) (Venue.Tick.splitTick ..).1
  · exact BankReleaseMark.real (computed h start live route) dest.data dest.size
      (by omega) (by omega) (by omega) (Venue.Tick.splitTick ..).1

end Program.BankReleasePhysical
