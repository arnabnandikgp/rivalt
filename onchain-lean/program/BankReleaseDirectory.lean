import BankReleasePointers

namespace Program.BankReleaseDirectory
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

def originSite (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (addr : RiskWire.Keys) (keys : Nat → Key) (v : Portfolio.Row) (left : Ptr) (raw : Raw) : Site :=
  ⟨BankReleaseLocator.ptr p xs keys raw.account.key,raw,location (rows s p xs) v,
    (planAt s p xs e addr v left).x⟩

def destinationSite (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (addr : RiskWire.Keys) (keys : Nat → Key) (v : Portfolio.Row) (left : Ptr) (raw : Raw) : Site :=
  ⟨BankReleaseLocator.ptr p xs keys raw.account.key,raw,target s p xs e addr v left,
    (planAt s p xs e addr v left).y⟩

theorem offsets (a : Site) (b : Site) (one : Resolved e risk shard tail a)
    (two : Resolved e risk shard tail b) (same : a.raw = b.raw) (off : a.loc.offset = b.loc.offset) :
    a.loc = b.loc := by
  have h := one.header
  rw [same] at h
  have side := h.2.2.2.1.symm.trans two.header.2.2.2.1
  have page := h.2.2.2.2.2.1.symm.trans two.header.2.2.2.2.2.1
  exact (show ∀ x y : Venue.Tick.Location, x.side = y.side → x.page = y.page →
    x.offset = y.offset → x = y from by
      rintro ⟨_,_,_⟩ ⟨_,_,_⟩ rfl rfl rfl;rfl) _ _ side page off

theorem paired (one : Resolved e risk shard tail src) (two : Resolved e risk shard tail dest)
    (keys : src.raw.account.key = dest.raw.account.key → src.p = dest.p)
    (apart : src.raw.account.key ≠ dest.raw.account.key → TickPath.apart src.p dest.p) :
    TickPath.Pages src dest := by
  have same (eq : src.p = dest.p) : src.raw = dest.raw := by
    by_cases key : src.raw.account.key = dest.raw.account.key
    · have sel := one.lookup
      rw [key,two.lookup] at sel
      exact (Option.some.inj sel).symm
    · have no := apart key
      unfold TickPath.apart at no
      rw [eq] at no
      omega
  refine ⟨same,fun ne => apart (mt keys ne),?_⟩
  constructor
  · intro eq
    have key := one.key
    rw [eq,two.key] at key
    exact ⟨keys (Option.some.inj key).symm,congrArg Venue.Tick.Location.offset eq⟩
  · rintro ⟨ptr,off⟩
    exact offsets _ _ one two (same ptr) off

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
    (live : Active (rows s p xs) v)
    (route : Route s u z fin p xs ctx e addr v left priorKey page oldRaw raw oldAcc acc mid dst)
include h start live route

theorem previous :
    let a := rows s p xs
    let site := originSite s p xs e addr keys v left oldRaw
    Resolved e a.risk (TickRule.shard a.exec) (witnesses s p xs) site ∧
      TickCell.occupied oldRaw site.loc.offset ∧
      TickInspect.valid (TickCell.entry oldRaw site.loc.offset) site.x.q := by
  intro a site
  have old := route.oldPage
  have valid := BankReleaseLive.range start.pass.allowed live
  have off : (location (rows s p xs) v).offset < 64 := (Venue.Tick.splitTick ..).1
  have size := (h.pages v start.ready start.pass.prep.loaded start.pass.allowed live
    priorKey oldRaw old.key old.selected).1
  obtain ⟨c,find,ok,_,_⟩ := old.prior
  unfold Venue.Tick.find at find
  rw [old.key] at find
  simp only [Option.bind_eq_bind,Option.bind_some,old.selected,Option.pure_def] at find
  obtain ⟨cell,hit,eq⟩ := Option.bind_eq_some_iff.mp find
  have cellEq : cell = c := (Prod.mk.inj (Option.some.inj eq)).2
  subst cell
  obtain ⟨header,occupied,rfl⟩ := (TickCell.host valid off c).mp hit
  have name := (RiskWire.lookup_bound old.selected).2
  exact ⟨⟨old.key.trans (congrArg some name.symm),by
    change RiskWire.lookup _ oldRaw.account.key = _;rw [name];exact old.selected,
    header,valid,off,size⟩,occupied,ok⟩

theorem destination :
    let a := rows s p xs
    Resolved e a.risk (TickRule.shard a.exec) (witnesses s p xs)
      (destinationSite s p xs e addr keys v left raw) := by
  intro a
  have hit := route.nextPage
  have valid := (start.gate.2.2.1 live).1
  have off : (target s p xs e addr v left).offset < 64 := (Venue.Tick.splitTick ..).1
  have size := (h.window v left start.ready start.pass.prep.loaded live valid
    page raw hit.derived hit.selected).1
  have name := (RiskWire.lookup_bound hit.selected).2
  exact ⟨hit.derived.trans (congrArg some name.symm),by
    change RiskWire.lookup _ raw.account.key = _;rw [name];exact hit.selected,
    hit.header,valid,off,size⟩

theorem pages :
    TickPath.Pages (originSite s p xs e addr keys v left oldRaw)
      (destinationSite s p xs e addr keys v left raw) := by
  have old := (previous h start live route).1
  have new := destination h start live route
  apply paired old new (fun eq => congrArg (BankReleaseLocator.ptr p xs keys) eq)
  intro ne
  have sep := BankReleaseLocator.apart h.toRuntimePages start old.lookup new.lookup ne
  rw [old.size,new.size] at sep
  exact sep

end Program.BankReleaseDirectory
