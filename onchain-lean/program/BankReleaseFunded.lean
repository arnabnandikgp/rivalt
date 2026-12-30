import BankReleasePaid

namespace Program.BankReleaseFunded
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

open BankReleaseArrive

open BankReleaseRemain

open BankReleasePaid (Gate)

def Admitted (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys)
    (v : Portfolio.Row) (left right : Ptr) :=
  Ready s p xs len e keys ∧ BankReleaseRow.Loaded s p xs e addr v ∧ Allowed (rows s p xs) v ∧
    Indexed e (rows s p xs) v (witnesses s p xs) ∧ Gate s p xs len e addr v left right

structure Start (s t u z y : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len ctx : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys)
    (v : Portfolio.Row) (left right : Ptr) : Prop where
  ready : Ready s p xs len e keys
  pass : Through s t u z p xs len ctx e addr v
  gate : Gate s p xs len e addr v left right
  afterTick : ReleaseBalance.after (layout p xs len) ctx left z = .ok () y

theorem Start.admitted (h : Start s t u z y' p xs len ctx e keys addr v left right) :
    Admitted s p xs len e keys addr v left right :=
  ⟨h.ready,h.pass.prep.loaded,h.pass.allowed,h.pass.indexed,h.gate⟩

theorem Start.funded (h : Start s t u z y' p xs len ctx e keys addr v left right) :
    Funded (rows s p xs) v (units s p xs len) left right :=
  Venue.Release.releaseFunded h.gate.1

variable (h : RuntimePages s p xs len e keys addr)
include h

theorem reachable :
    Admitted s p xs len e keys addr v left right ↔
      ∃ ctx t u z y, Start s t u z y p xs len ctx e keys addr v left right := by
  constructor
  · rintro ⟨ready,load,ok,idx,gate⟩
    obtain ⟨ctx,t,u,z,pass⟩ := BankReleaseAt.reach h.toPrevious ready load ok idx
    obtain ⟨y,op⟩ := BankReleasePaid.sufficient h ready pass gate
    exact ⟨ctx,t,u,z,y,ready,pass,gate,op⟩
  · rintro ⟨_,_,_,_,_,start⟩
    exact start.admitted

theorem entry :
    ReleaseSigned.entry p s = .ok () post ↔
      ∃ v left right ctx t u z y, Start s t u z y p xs len ctx e keys addr v left right ∧
        ReleaseRoute.tail (layout p xs len) ctx (units s p xs len) left right y = .ok () post := by
  constructor
  · intro op
    obtain ⟨ready,v,load,ok,idx⟩ := needed h.toPrevious op
    obtain ⟨ctx,t,u,z,pass⟩ := BankReleaseAt.reach h.toPrevious ready load ok idx
    obtain ⟨l,r,y,gate,done,tail⟩ := (BankReleasePaid.entry h ready pass).mp op
    exact ⟨v,l,r,ctx,t,u,z,y,⟨ready,pass,gate,done⟩,tail⟩
  · rintro ⟨_,l,r,_,_,_,_,y,start,tail⟩
    exact (BankReleasePaid.entry h start.ready start.pass).mpr ⟨l,r,y,start.gate,start.afterTick,tail⟩

theorem funded (op : ReleaseSigned.entry p s = .ok () post) :
    ∃ v left right, Admitted s p xs len e keys addr v left right ∧
      Funded (rows s p xs) v (units s p xs len) left right := by
  obtain ⟨v,l,r,_,_,_,_,_,start,_⟩ := (entry h).mp op
  exact ⟨v,l,r,start.admitted,start.funded⟩

theorem refused (bad : ¬ ∃ v l r, Admitted s p xs len e keys addr v l r) :
    (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s := by
  cases op : ReleaseSigned.entry p s with
  | err => exact ⟨⟨_,_,rfl⟩,rfl⟩
  | ok value state =>
    cases value
    obtain ⟨v,l,r,yes,_⟩ := funded h op
    exact (bad ⟨v,l,r,yes⟩).elim

end Program.BankReleaseFunded
