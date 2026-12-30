import BankReleaseImages

namespace Program.BankReleaseBodies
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

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
    (live : Active (rows s p xs) v)
    (route : Route s u z fin p xs ctx e addr v left priorKey page oldRaw raw oldAcc acc mid dst)
include h start live route

theorem savedValues :
    ∀ j : Ptr, (ctx+240).toNat ≤ j.toNat → j.toNat < (ctx+240).toNat+83 → fin.mem j = z.mem j := by
  have high := BankReleaseOldView.top h.toPrevious start.pass.prep
  have low := route.oldPage.view.lo
  have f := (BankReleaseNewVisit.data h.toRuntimePages start.ready start.pass live route.made).1
  have lev := f.level
  have prev : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have member : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have last : (ctx+424).toNat = ctx.toNat+424 := u64_add_ofNat_toNat_noWrap (k := 424) (by omega)
  intro j ge lt
  rw [route.last]
  exact (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
    ((route.nextPage.effect.keep j (by omega) (.inr (by omega))).trans (f.keep j (by omega) (.inl (by omega))))

theorem carried :
    Mark fin (ctx+240) (location (rows s p xs) v) (planAt s p xs e addr v left).x ∧
    (fin.readU64 (ctx+240+19)).toNat = TickRule.generation (rows s p xs).exec := by
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have gen : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  obtain ⟨mark,prior⟩ := oldMark h start live route
  have keep := savedValues h start live route
  have same : fin.readU64 (ctx+240+19) = z.readU64 (ctx+240+19) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => keep j (by omega) (by omega))
  exact ⟨BankReleaseMark.copy mark (by omega) (fun j ge lt _ => keep j ge lt),by rw [same];exact prior⟩

theorem computed :
    Mark fin (ctx+328) (target s p xs e addr v left) (planAt s p xs e addr v left).y := by
  have data := BankReleaseSnapshot.input h.toPrevious start.ready start.pass
  have im := BankReleaseUpdated.built data (left := left) route.made
  have r := resolved start.ready start.pass.prep.loaded start.pass.allowed (h.derived start.ready)
  have mark := BankReleaseImages.next r im live (cash := BankReleaseRun.units s p xs len)
    (right := right) start.gate.1 start.pass.prep.loaded.2
  have high := BankReleaseOldView.top h.toPrevious start.pass.prep
  have low := route.oldPage.view.lo
  have lev := (BankReleaseNewVisit.data h.toRuntimePages start.ready start.pass live route.made).1.level
  have member : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have last : (ctx+424).toNat = ctx.toNat+424 := u64_add_ofNat_toNat_noWrap (k := 424) (by omega)
  rw [route.last]
  exact BankReleaseMark.afterLookup mark route.nextPage.effect (by omega) (by omega) (by omega) (by omega) _

theorem links :
    let x := originSite s p xs e addr keys v left oldRaw
    let y := destinationSite s p xs e addr keys v left raw
    (fin.readU64 (ctx+416) = x.p ∧ AccountView.dataPtr oldAcc = x.p) ∧
    (fin.readU64 (ctx+424) = y.p ∧ AccountView.dataPtr acc = y.p) := by
  intro x y
  obtain ⟨a,b⟩ := BankReleasePointers.origin h start live route
  obtain ⟨c,d⟩ := BankReleasePointers.destination h start live route
  have fromKey := (RiskWire.lookup_bound route.oldPage.selected).2
  have toKey := (RiskWire.lookup_bound route.nextPage.selected).2
  rw [← fromKey] at b
  rw [← toKey] at d
  exact ⟨⟨a.trans b,b⟩,c.trans d,d⟩

end Program.BankReleaseBodies
