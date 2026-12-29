import BankReleaseBind

namespace Program.BankReleaseSigned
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

open ReleaseBranch (Mode)
open BankReleaseCoherent (Consistent)
open BankReleaseBind (modeAt)
open BankReleaseDecision (Accept)
variable {mode : Mode} {change : Venue.Tick.Change} {out : Cross.Stage} {seq rev : Ptr} {cashOut : Raw}

structure Service (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) : Prop
    extends toCollection : BankReleaseCollection.Service s p xs len e keys addr where
  initial : Ready s p xs len e keys → Consistent e (rows s p xs) (witnesses s p xs)

/-- A successful live movement names the two signed slots, including
when they denote the same page or the same cell. -/
def Sites (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (keys : Nat → Key) (addr : RiskWire.Keys) (v : Portfolio.Row) (left : Ptr) (mode : Mode) : Prop :=
  let a := rows s p xs
  let tail := witnesses s p xs
  (¬ Active a v ∧ mode = .inactive) ∨
  (Active a v ∧ ∃ oldRaw raw, mode = modeAt s p xs e addr keys v left oldRaw raw ∧
    TickAgreement.Context e a.risk a.exec tail (originSite s p xs e addr keys v left oldRaw)
      (destinationSite s p xs e addr keys v left raw) (word a.risk 56))

structure Receipt (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) (v : Portfolio.Row)
    (left right : Ptr) (mode : Mode) (c : Venue.Tick.Change) (out : Cross.Stage)
    (seq rev : Ptr) (cashOut : Raw) : Prop
    extends BankReleaseEffects.Effects s post p xs len e keys addr v left right mode c out seq rev cashOut where
  sites : Sites s p xs e keys addr v left mode
  separate : ReleaseReorder.different addr.settlement mode

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) :=
  ∃ v left right mode c out seq rev cashOut,
    Receipt s post p xs len e keys addr v left right mode c out seq rev cashOut

variable (h : Service s p xs len e keys addr)
include h

theorem valid (start : Start s t u z fin p xs len ctx e keys addr v left right) :
    ∃ mode, BankReleaseReady.Input s fin p xs len ctx e addr v left mode ∧
      Sites s p xs e keys addr v left mode := by
  by_cases live : Active (rows s p xs) v
  · obtain ⟨_,_,oldRaw,raw,_,_,_,_,route⟩ :=
      BankReleaseArrive.active h.toRuntimePages start.ready start.pass live start.afterTick
    have ok := h.initial start.ready
    exact ⟨_,BankReleaseBind.input h.toCollection start live route ok,.inr ⟨live,oldRaw,raw,rfl,
      BankReleaseCoherent.context h.toCollection start live route ok⟩⟩
  · exact ⟨.inactive,BankReleaseNoPage.input h.toCollection start live,.inl ⟨live,rfl⟩⟩

theorem covered : BankReleaseDecision.Covered s p xs len e keys addr := by
  intro t u z fin ctx v left right start
  obtain ⟨m,input,_⟩ := valid h start
  exact ⟨m,input⟩

theorem decision : FundSpec.Spec s (ReleaseSigned.entry p) (Accept s p xs len e keys addr)
    (fun post => Output s post p xs len e keys addr) := by
  refine ⟨(BankReleaseDecision.decision h.toCollection (covered h)).complete,?_⟩
  intro post op
  obtain ⟨v,left,right,ctx,t,u,z,fin,start,tail⟩ := (BankReleaseFunded.entry h.toRuntimePages).mp op
  obtain ⟨mode,input,sites⟩ := valid h start
  obtain ⟨c,out,i,j,l,r⟩ := ReleaseFlowTail.receipt input tail
  have proof := BankReleaseEffects.final h.toCollection start input r
  exact ⟨⟨v,left,right,proof.admitted,c,out,i,j,l,proof.decision⟩,
    v,left,right,mode,c,out,i,j,l,proof,sites,input.distinct⟩

theorem refused (bad : ¬ Accept s p xs len e keys addr) :
    (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s :=
  BankReleaseDecision.refused h.toCollection (covered h) bad

theorem complete :
    ((∃ post, ReleaseSigned.entry p s = .ok () post) ↔ Accept s p xs len e keys addr) ∧
    (∀ post, ReleaseSigned.entry p s = .ok () post → Output s post p xs len e keys addr) ∧
    (¬ Accept s p xs len e keys addr →
      (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
        OwnerReceipt.visible s (ReleaseSigned.entry p s) = s) := by
  have d := decision h
  exact ⟨⟨fun ⟨_,op⟩ => (d.committed op).1,d.complete⟩,
    fun _ op => (d.committed op).2,refused h⟩

end Program.BankReleaseSigned
