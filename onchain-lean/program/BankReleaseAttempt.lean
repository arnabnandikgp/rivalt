import BankReleaseFailure

namespace Program.BankReleaseAttempt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseAt BankReleaseFunded
open BankReleaseReady (planAt)
open BankReleaseRun (units)
open BankReleaseDecision (Accept)
open BankReleaseSigned (Service Sites)
variable {ctx left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {z fin : SvmState} {mode : ReleaseBranch.Mode} {change : Venue.Tick.Change} {out : Cross.Stage}
    {seq rev : Ptr} {cashOut : Raw}

def Attempt (s : SvmState) (p code : Ptr) (logs : List Bytes) :=
  ∃ post, ReleaseSigned.entry p s = .err code post ∧
    traceOf post = traceOf (OwnerTriple.logged s logs) ∧ OwnerReceipt.visible s (ReleaseSigned.entry p s) = s

variable (h : Service s p xs len e keys addr)
include h

theorem tail (start : Start s t u z fin p xs len ctx e keys addr v left right) :
    ReleaseSigned.entry p s =
      ReleaseRoute.tail (layout p xs len) ctx (units s p xs len) left right fin := by
  have im := BankReleaseRemain.inputs h.toRuntimePages start.ready start.pass
  have paid := (ReleaseBalance.agrees im).mpr ⟨start.gate.1,start.afterTick⟩
  rw [(boundary h.toProfile start.ready).2,ReleaseRoute.execute,CollectSequence.bind start.pass.prep.started,
    CollectSequence.bind paid]

theorem unused (adm : Admitted s p xs len e keys addr v left right) :
    ∃ mode, Sites s p xs e keys addr v left mode ∧ ∀ out,
      ReleaseCollectRow.host e (rows s p xs).domain.account.key (rows s p xs).pos
        (ReleaseReorder.initial (planAt s p xs e addr v left) mode (rows s p xs).margin)
        addr v = some out →
      Cross.accountSet (BankReleaseWitness.witnesses s p xs) out.used = false →
      Attempt s p 6028 out.logs := by
  obtain ⟨ctx,t,u,z,fin,start⟩ := (BankReleaseFunded.reachable h.toRuntimePages).mp adm
  obtain ⟨mode,input,sites⟩ := BankReleaseSigned.valid h start
  refine ⟨mode,sites,?_⟩
  intro out hit no
  obtain ⟨y,failed,trace⟩ := ReleaseFlowRefusal.unused input (units s p xs len) left right hit no
  have quiet := (BankReleaseFrame.bank h.toRuntimePages start).trace
  have err := (tail h start).trans failed
  exact ⟨y,err,trace.trans (ReleaseFlowResult.append _ quiet),by rw [err];rfl⟩

theorem late (adm : Admitted s p xs len e keys addr v left right)
    (mig : (planAt s p xs e addr v left).migration = some change)
    (ok : ReleaseCollectCheck.allowed e (rows s p xs).domain.account.key (rows s p xs).pos
      (BankReleaseWitness.witnesses s p xs) (ReleaseReorder.migrated change (rows s p xs).margin)
      addr v out)
    (inc : Transfer.next (word (rows s p xs).exec 108) = some seq)
    (no : Transfer.next (word (rows s p xs).margin 101) = none ∨
      Venue.Release.credit (rows s p xs).ledger (ReleasePayment.credit v).atoms.toNat = none) :
    Attempt s p 6010 (out.logs ++ [(planAt s p xs e addr v left).event seq change]) := by
  obtain ⟨ctx,t,u,z,fin,start⟩ := (BankReleaseFunded.reachable h.toRuntimePages).mp adm
  obtain ⟨mode,input,_⟩ := BankReleaseSigned.valid h start
  obtain ⟨y,failed,trace⟩ := ReleaseFlowRefusal.late input (units s p xs len) left right mig ok inc no
  have quiet := (BankReleaseFrame.bank h.toRuntimePages start).trace
  have err := (tail h start).trans failed
  exact ⟨y,err,trace.trans (ReleaseFlowResult.append _ quiet),by rw [err];rfl⟩

end Program.BankReleaseAttempt
