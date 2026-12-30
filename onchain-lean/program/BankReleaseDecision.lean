import BankReleaseEffects

namespace Program.BankReleaseDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare BankReleaseMember BankReleaseClass BankReleaseWitness BankReleaseCarry
open BankReleasePrevious BankReleaseAt BankReleaseSnapshot BankReleaseNewVisit BankReleaseArrive
open BankReleaseFunded TickMemberRead
open scoped Classical
variable {ctx left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {a : Accounts} {z fin : SvmState} {depth : Nat} {tail : List Raw} {visits : List Key}

open BankReleaseFrame
open WideMemory (value)
variable {lp : Ptr} {vault : Ptr}

open BankReleaseRegisters
open BankWithdrawalTable (segment)
open CollectPoolLocator (Located)
variable {m : Nat} {name : Key} {raw : Raw}

open BankReleaseLocator (ledger)
open CollectView (View)
variable {priorKey page : Key} {acc oldAcc : Ptr} {oldRaw : Raw} {mid dst : SvmState}

open BankReleaseCursor
open Portfolio CollectCharge

open BankReleaseDebit
variable {q : Ptr}

open BankReleaseCharge

open BankReleaseCollection (Service)
open ReleaseBranch (Mode)
variable {mode : Mode}

open BankReleasePlacement
open ReleaseReorder (different)
open TickPath (Site)
variable {src dest : Site} {cap : Ptr}

open BankReleaseReady (Members planAt)

open BankReleaseRun (units)
variable {change : Venue.Tick.Change} {out : Cross.Stage} {seq rev : Ptr} {cashOut : Raw}

open BankReleaseFixed (Outside Unchanged Post)
open CollectShardHost (updated)

open BankReleasePoolWrite (Pool)
open ReleaseFlowResult (pageImages)
open ReleaseRequest (Book)

open BankReleaseEffects (Effects)

/-- Financial decision on the supplied bank, including the exact
witness set, both revision increments and the ledger reclassification. -/
def Accept (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) :=
  ∃ v left right, Admitted s p xs len e keys addr v left right ∧
    ∃ c out seq rev cashOut, ReleaseRequest.accepts (request s p xs e addr v) (units s p xs len)
      left right c out seq rev cashOut

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) :=
  ∃ v left right mode c out seq rev cashOut,
    Effects s post p xs len e keys addr v left right mode c out seq rev cashOut

def Covered (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) :=
  ∀ t u z fin ctx v left right, Start s t u z fin p xs len ctx e keys addr v left right →
    ∃ mode, BankReleaseReady.Input s fin p xs len ctx e addr v left mode

def Inactive (a : Accounts) := orders a.pos = true ∨ (Venue.Release.leg a.pos).q = 0

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
include h

theorem inactive (off : Inactive (rows s p xs)) : Covered s p xs len e keys addr := by
  intro t u z fin ctx v left right start
  refine ⟨.inactive,BankReleaseNoPage.input h start ?_⟩
  intro active
  rcases off with pending|flat
  · rw [active.1] at pending;contradiction
  · apply active.2
    rw [BankReleaseRow.leg start.pass.prep.loaded];exact flat

theorem decision (covered : Covered s p xs len e keys addr) :
    FundSpec.Spec s (ReleaseSigned.entry p) (Accept s p xs len e keys addr)
      (fun post => Output s post p xs len e keys addr) := by
  constructor
  · rintro ⟨v,left,right,yes,c,out,i,j,l,_,_,allowed⟩
    obtain ⟨ctx,t,u,z,fin,start⟩ := (BankReleaseFunded.reachable h.toRuntimePages).mp yes
    obtain ⟨mode,input⟩ := covered _ _ _ _ _ _ _ _ start
    obtain ⟨post,tail⟩ := (ReleaseFlowTail.decision input (units s p xs len) left right).mpr
      ⟨c,out,i,j,l,allowed⟩
    exact ⟨post,(BankReleaseFunded.entry h.toRuntimePages).mpr
      ⟨v,left,right,ctx,t,u,z,fin,start,tail⟩⟩
  · intro post op
    obtain ⟨v,left,right,ctx,t,u,z,fin,start,tail⟩ := (BankReleaseFunded.entry h.toRuntimePages).mp op
    obtain ⟨mode,input⟩ := covered _ _ _ _ _ _ _ _ start
    obtain ⟨c,out,i,j,l,r⟩ := ReleaseFlowTail.receipt input tail
    have proof := BankReleaseEffects.final h start input r
    exact ⟨⟨v,left,right,proof.admitted,c,out,i,j,l,proof.decision⟩,
      v,left,right,mode,c,out,i,j,l,proof⟩

theorem refused (covered : Covered s p xs len e keys addr) (bad : ¬ Accept s p xs len e keys addr) :
    (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s := by
  cases op : ReleaseSigned.entry p s with
  | err => exact ⟨⟨_,_,rfl⟩,rfl⟩
  | ok value state =>
    cases value
    exact (bad ((decision h covered).committed op).1).elim

theorem completeInactive (off : Inactive (rows s p xs)) :
    ((∃ post, ReleaseSigned.entry p s = .ok () post) ↔ Accept s p xs len e keys addr) ∧
    (∀ post, ReleaseSigned.entry p s = .ok () post → Output s post p xs len e keys addr) ∧
    (¬ Accept s p xs len e keys addr →
      (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
        OwnerReceipt.visible s (ReleaseSigned.entry p s) = s) := by
  have d := decision h (inactive h off)
  exact ⟨⟨fun ⟨_,op⟩ => (d.committed op).1,d.complete⟩,
    fun _ op => (d.committed op).2,refused h (inactive h off)⟩

end Program.BankReleaseDecision
