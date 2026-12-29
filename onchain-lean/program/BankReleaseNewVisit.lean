import BankReleaseUpdated

namespace Program.BankReleaseNewVisit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare TickMemberRead
variable {ctx width n : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {b : ReleaseRoute.Slots} {z : SvmState}

open BankReleaseMember TickMemberTag

open BankReleaseClass
open scoped Classical
variable {left : Ptr}

variable {depth : Nat} {tail : List Raw} {visits : List Key} {rec : Ptr}

open BankReleaseCarry

open BankReleaseWitness
open TickOldCell (saved)
open TickLocationImage (locationBytes)
variable {page : Key}

open BankReleaseLive

open BankReleaseVisit
variable {raw : Raw} {right : Ptr}

open BankReleaseLocation
variable {w' : SvmState}

open BankReleasePrior
open BankReleaseAfter

open BankReleasePrevious
open BankReleaseRun (units)
open BankReleaseOff (Funded Payment)

open BankReleaseAt
open ReleaseRequest (Book Resolved)
variable {acc : Ptr} {y' : SvmState}

open BankReleaseSnapshot
variable {mid dst : SvmState}

open BankReleaseOldView
open ReleaseNext (build loc onPage)
variable {req : Book}

open BankReleaseUpdated
variable {priorKey : Key}

abbrev target (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) (left : Ptr) :=
  loc (request s p xs e addr v) left (stride (rows s p xs))

abbrev new (p : Ptr) (xs : List SerializedAccSpec) (ctx left : Ptr) (a : Accounts) :=
  TickAfter.make ctx (pp p xs) left (stride a)

structure RuntimePages (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) : Prop
    extends toPrevious : BankReleasePrevious.Service s p xs len e keys addr where
  spaceNext : 1896 ≤ s.stackSp.toNat
  derived : Ready s p xs len e keys → Derivation e (rows s p xs) addr
  destination : ∀ ctx t u z mid v left, Ready s p xs len e keys →
    Through s t u z p xs len ctx e addr v → Active (rows s p xs) v →
    new p xs ctx left (rows s p xs) z = .ok () mid →
    ∃ page, Response mid ctx (recAt p xs) (ctx+328) e (rows s p xs) (target s p xs e addr v left) page
  window : ∀ v left, Ready s p xs len e keys → BankReleaseRow.Loaded s p xs e addr v →
    Active (rows s p xs) v → TickLocate.valid (target s p xs e addr v left) →
    ∀ page raw, Venue.Tick.pageKey e (rows s p xs).risk (Wire.read (rows s p xs).exec.data 79 2)
      (target s p xs e addr v left) = some page → RiskWire.lookup (witnesses s p xs) page = some raw →
      Window s raw

abbrev Next (mid : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (e : Governance.Env) (a : Accounts) (tail : List Raw) (addr : RiskWire.Keys)
    (priorKey page : Key) (dest : Venue.Tick.Location) :=
  TickVisit.Inputs mid ctx (recAt p xs) (ctx+328) e a.exec a.risk dest tail
    [priorKey,addr.risk,addr.state] page

variable {dest : Venue.Tick.Location}

theorem key (visit : Next mid p xs ctx e a tail addr priorKey page dest) :
    Venue.Tick.pageKey e a.risk (Wire.read a.exec.data 79 2) dest = some page := by
  have hi := visit.view.hi
  obtain ⟨w,_,_,_,op⟩ := TickAddress.returned visit.room visit.view.lo (by omega) visit.key
  change (e.derive (TickHeader.seeds a.risk (Wire.read a.exec.data 79 2) dest)).map _ = _
  rw [visit.bump w op]
  rfl

variable (h : RuntimePages s p xs len e keys addr)
include h

theorem data (ready : Ready s p xs len e keys) (pass : Through s t u z p xs len ctx e addr v)
    (live : Active (rows s p xs) v) (made : new p xs ctx left (rows s p xs) z = .ok () mid) :
    TickMemberFrame.Frame z mid (ctx+328) 96 ∧
    TickMemberActive.Fields mid (ctx+328) ((request s p xs e addr v).plan left).y ∧
    BytesAt mid (ctx+328) (locationBytes (target s p xs e addr v left)) :=
  BankReleaseUpdated.active (resolved ready pass.prep.loaded pass.allowed (h.derived ready))
    (BankReleaseUpdated.built (BankReleaseSnapshot.input h.toPrevious ready pass) made) live

theorem lookup (ready : Ready s p xs len e keys) (pass : Through s t u z p xs len ctx e addr v)
    (live : Active (rows s p xs) v) (made : new p xs ctx left (rows s p xs) z = .ok () mid)
    (tab : CollectView.View z ctx (witnesses s p xs) [priorKey,addr.risk,addr.state]) :
    ∃ page, Next mid p xs ctx e (rows s p xs) (witnesses s p xs) addr priorKey page
        (target s p xs e addr v left) ∧
      ∀ raw, RiskWire.lookup (witnesses s p xs) page = some raw → Window mid raw := by
  obtain ⟨page,resp⟩ := h.destination ctx t u z mid v left ready pass live made
  have input := BankReleaseSnapshot.input h.toPrevious ready pass
  have ans := resolved ready pass.prep.loaded pass.allowed (h.derived ready)
  have valid := BankReleaseUpdated.range ans input made live
  have high := BankReleaseOldView.top h.toPrevious pass.prep
  have stack := h.spaceNext
  obtain ⟨f,_,atNew⟩ := data h ready pass live made
  have keep := BankReleaseUpdated.before f tab.lo high
  obtain ⟨view,pid⟩ := carry tab keep
  have lev := f.level
  have lvl := pass.kept.level
  rw [Cost,dite_eq_left live] at lvl
  have l := pass.prep.bank.level
  have sh := ready.2.2.2.1
  have lo := ready.1.1
  have src := BankWithdrawalSlot.image h.wire (i := 5) (by omega) sh.record.original
    (h.passive sh 5 (by decide) (by decide))
  have recHigh : 0x400000000 ≤ (recAt p xs).toNat := src.above
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have visit : Next mid p xs ctx e (rows s p xs) (witnesses s p xs) addr priorKey page
      (target s p xs e addr v left) := by
    refine ⟨view,by split at l <;> omega,?_,?_,recHigh,input.size,linked ready,atNew,by omega,
      valid,resp.1,resp.2⟩
    · rw [pid];exact CollectProgress.held keep.2.1 (program h.toPrevious pass)
    · exact FundEvent.move input.record (fun j ge _ => keep.2.1 j
        (Nat.le_trans recHigh ge))
  refine ⟨page,visit,?_⟩
  intro raw sel
  have win := h.window v left ready pass.prep.loaded live valid page raw (key visit) sel
  have st := BankWithdrawalSlot.stable h.wire (signed pass.prep pass.kept)
  exact BankReleasePrevious.moved win fun j ge => (keep.2.1 j ge).trans (st j ge)

end Program.BankReleaseNewVisit
