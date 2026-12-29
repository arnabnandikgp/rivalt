import BankReleasePrevious

namespace Program.BankReleaseAt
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
variable {loc : Venue.Tick.Location} {page : Key}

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

def Previous (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) :=
  Ready s p xs len e keys ∧ ∃ v, BankReleaseRow.Loaded s p xs e addr v ∧
    Allowed (rows s p xs) v ∧ Indexed e (rows s p xs) v (witnesses s p xs)

structure Through (s t u z : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len ctx : Ptr)
    (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) : Prop where
  prep : Prepared s t u p xs len ctx e addr v
  allowed : Allowed (rows s p xs) v
  indexed : Indexed e (rows s p xs) v (witnesses s p xs)
  op : old p xs ctx u = .ok () z
  kept : Kept u z ctx (Cost (rows s p xs) v)

variable (h : BankReleasePrevious.Service s p xs len e keys addr)
include h

theorem needed (ok : ReleaseSigned.entry p s = .ok () post) : Previous s p xs len e keys addr := by
  obtain ⟨ready,v,load,allowed⟩ := BankReleaseGuard.necessary h.toService ok
  obtain ⟨ctx,t,u,z,prep,input,made,im,off⟩ := BankReleaseGuard.reach h.toService ready load allowed
  have d := decideOld h ready prep allowed input made im off
  rw [prep.remaining] at ok
  obtain ⟨_,op⟩ := BankReleaseGuard.before ok
  exact ⟨ready,v,load,allowed,(d.committed op).1⟩

theorem reach (ready : Ready s p xs len e keys) (load : BankReleaseRow.Loaded s p xs e addr v)
    (ok : Allowed (rows s p xs) v) (pages : Indexed e (rows s p xs) v (witnesses s p xs)) :
    ∃ ctx t u z, Through s t u z p xs len ctx e addr v := by
  obtain ⟨ctx,t,u,z,prep,input,made,im,off⟩ := BankReleaseGuard.reach h.toService ready load ok
  have d := decideOld h ready prep ok input made im off
  obtain ⟨w,op⟩ := d.complete pages
  exact ⟨ctx,t,u,w,prep,ok,pages,op,(d.committed op).2⟩

theorem atPayment (ready : Ready s p xs len e keys) (pass : Through s t u z p xs len ctx e addr v) :
    ReadyToPay t z p xs ctx (rows s p xs) v ∧ After z p xs ctx (rows s p xs) v ∧
    BytesAt z (recAt p xs) (rows s p xs).exec.data ∧
    (stride (rows s p xs)).toNat = Wire.read (rows s p xs).risk.data 46 8 := by
  have input := BankReleaseMember.checked h.toMarket ready pass.prep h.roomMember (h.width ready)
  have room := h.pageRoom
  exact ⟨settled pass.prep input pass.op pass.kept,
    nextInputs h.toService ready pass.prep pass.kept (by unfold Cost;split <;> omega)⟩

theorem refused (bad : ¬ Previous s p xs len e keys addr) :
    (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s := by
  cases op : ReleaseSigned.entry p s with
  | err => exact ⟨⟨_,_,rfl⟩,rfl⟩
  | ok value state =>
    cases value
    exact (bad (needed h op)).elim

end Program.BankReleaseAt
