import BankReleaseLanding

namespace Program.BankReleaseArrive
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

open BankReleaseNewVisit
variable {dest : Venue.Tick.Location} {ptr : Ptr}

open BankReleaseLanding
variable {oldRaw : Raw} {oldAcc : Ptr}

def Destination (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) (left : Ptr) :=
  Active (rows s p xs) v →
    TickLocate.valid (target s p xs e addr v left) ∧
    Present e (rows s p xs) (witnesses s p xs) (target s p xs e addr v left)

structure Route (s u z y : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) (left : Ptr)
    (priorKey page : Key) (oldRaw raw : Raw) (oldAcc acc : Ptr) (mid dst : SvmState) : Prop where
  oldPage : Seen u z p xs ctx e (rows s p xs) v (witnesses s p xs) addr priorKey oldRaw oldAcc
  made : new p xs ctx left (rows s p xs) z = .ok () mid
  nextPage : Hit mid dst ctx e (rows s p xs) (witnesses s p xs) addr priorKey
    (target s p xs e addr v left) page raw acc
  last : y = dst.writeU64 (ctx+424) (AccountView.dataPtr acc)
  seq : y.readU64 (recAt p xs+108) ≠ 0xffffffffffffffff

def Live (s u z y : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) (left : Ptr) :=
  ∃ k page oldRaw raw oldAcc acc mid dst,
    Route s u z y p xs ctx e addr v left k page oldRaw raw oldAcc acc mid dst

variable (h : RuntimePages s p xs len e keys addr)
    (ready : Ready s p xs len e keys) (pass : Through s t u z p xs len ctx e addr v)
include h ready pass

theorem active (live : Active (rows s p xs) v)
    (op : ReleaseBalance.after (layout p xs len) ctx left z = .ok () y') :
    Live s u z y' p xs ctx e addr v left := by
  have d := BankReleaseSnapshot.input h.toPrevious ready pass
  obtain ⟨go,mid,made,_⟩ := (TickAfter.decision d.data).mp op
  obtain ⟨ptr,dst,used,last,seq⟩ := (TickAfter.indexedPage d.data go made live).mp op
  obtain ⟨k,oldRaw,oldAcc,prior⟩ := seen h.toPrevious ready pass live
  obtain ⟨page,visit,win⟩ := BankReleaseNewVisit.lookup h ready pass live made prior.view
  obtain ⟨raw,acc,hit,eq⟩ := BankReleaseLanding.accepted visit win used
  subst ptr
  exact ⟨k,page,oldRaw,raw,oldAcc,acc,mid,dst,prior,made,hit,last,seq⟩

theorem required (op : ReleaseBalance.after (layout p xs len) ctx left z = .ok () y') :
    Destination s p xs e addr v left := by
  intro live
  obtain ⟨_,page,_,raw,_,_,_,_,route⟩ := active h ready pass live op
  have ans := resolved ready pass.prep.loaded pass.allowed (h.derived ready)
  have input := BankReleaseSnapshot.input h.toPrevious ready pass
  have n := route.nextPage
  exact ⟨BankReleaseUpdated.range ans input route.made live,
    page,raw,n.derived,n.selected,n.header⟩

theorem sufficient (ok : Destination s p xs e addr v left) :
    ReleaseNext.Destination z (layout p xs len) ctx left (stride (rows s p xs))
      (request s p xs e addr v) := by
  refine ⟨fun live => (ok live).1,?_⟩
  intro live mid made
  obtain ⟨k,_,_,prior⟩ := seen h.toPrevious ready pass live
  obtain ⟨page,visit,win⟩ := BankReleaseNewVisit.lookup h ready pass live made prior.view
  obtain ⟨raw,sel,window,hdr⟩ := BankReleaseLanding.present visit win (ok live).2
  exact ⟨page,raw,[k,addr.risk,addr.state],visit,sel,window.1,window.2,hdr⟩

end Program.BankReleaseArrive
