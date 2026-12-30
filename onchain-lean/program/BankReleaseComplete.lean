import BankReleaseAttempt

namespace Program.BankReleaseComplete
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

open BankReleaseFailure (Failure)
open BankReleaseConservation (Conserved)
open BankReleasePreserved (writes)

/-- Signed source receipt including the full reread of the post-state,
the deterministic order of the supplied accounts and the exact trace. -/
def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) :=
  ∃ v left right mode c out seq rev cashOut,
    BankReleaseSigned.Receipt s post p xs len e keys addr v left right mode c out seq rev cashOut ∧
    BankRetain.Preserved (CollectTable.input s) post p xs len (writes keys addr v mode) ∧
    records post p xs = (ReleaseRequest.result (BankReleaseSnapshot.request s p xs e addr v)
      (units s p xs len) left right c out seq rev cashOut).1 ∧
    Conserved (rows s p xs) (rows post p xs)

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) : SvmStep Unit → Prop
  | .ok _ post => Accept s p xs len e keys addr ∧ Output s post p xs len e keys addr
  | .err code post => ¬ Accept s p xs len e keys addr ∧ Failure s post p xs len code ∧
      OwnerReceipt.visible s (.err code post) = s

variable (h : Service s p xs len e keys addr)
include h

theorem committed (ok : ReleaseSigned.entry p s = .ok () post) :
    Output s post p xs len e keys addr := by
  obtain ⟨v,l,r,m,c,o,i,j,k,eff⟩ := (BankReleaseSigned.decision h).committed ok |>.2
  exact ⟨v,l,r,m,c,o,i,j,k,eff,BankReleasePreserved.retained h eff,
    BankReleaseReadback.readback h eff,BankReleaseConservation.conserved h eff⟩

theorem refused : (¬ Accept s p xs len e keys addr) ↔
    ∃ code post, ReleaseSigned.entry p s = .err code post ∧ Failure s post p xs len code ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s := by
  constructor
  · intro no
    obtain ⟨⟨code,post,err⟩,back⟩ := BankReleaseSigned.refused h no
    exact ⟨code,post,err,BankReleaseFailure.failed h.toProfile err,back⟩
  · rintro ⟨code,post,err,_⟩ yes
    obtain ⟨t,ok⟩ := (BankReleaseSigned.decision h).complete yes
    rw [err] at ok
    contradiction

theorem complete : Receipt s p xs len e keys addr (ReleaseSigned.entry p s) := by
  cases op : ReleaseSigned.entry p s with
  | ok a t =>
    cases a
    exact ⟨((BankReleaseSigned.decision h).committed op).1,committed h op⟩
  | err c t =>
    have fail := BankReleaseFailure.failed h.toProfile op
    exact ⟨(refused h).mpr ⟨c,t,op,fail,by rw [op];rfl⟩,fail,rfl⟩

end Program.BankReleaseComplete
