import BankReleaseRow

namespace Program.BankReleasePrepare
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

open BankReleaseAdmission BankReleaseAuthority

open BankReleasePrefix
open BankWithdrawalTable (segment)
open BankWithdrawalSlot
variable {m : Nat} {ctx count cursor : Ptr}

open BankReleaseWitness BankReleaseAllocate

open BankReleaseBoot
variable {q : Ptr} {ip : Raw} {addr : RiskWire.Keys}

open BankReleaseWindow
variable {c : CashAccounts.Context} {tail : List Raw} {v : Portfolio.Row}

open BankReleaseSite
variable {name : Key} {raw : Raw}

open BankReleaseLookup

open BankReleaseRow BankReleaseRun
variable {n : Ptr}

def finish (ctx p r a n : Ptr) : SolanaM UInt64 := do
  Tick.before ctx r p a
  let available ← Collect.admit ctx (← loadU64 p 45) (← loadU64 p 137) n
  let left := available - n
  Tick.after ctx r p a left
  return left

theorem splitSettle (ctx p r a n : Ptr) :
    Release.settle ctx p r a n =
      (Collect.prepare ctx (p+53) (ctx+160) >>= fun _ => finish ctx p r a n) := rfl

def proceed (b : ReleaseRoute.Slots) (ctx n : Ptr) : SolanaM Unit := do
  let left ← finish ctx (AccountView.dataPtr b.pos) (AccountView.dataPtr b.record)
    (AccountView.dataPtr b.layout) n
  let dest ← loadU64 (AccountView.dataPtr b.margin) 83
  SolanaM.require (dest ≤ 1000000000000000-n) 6009
  ReleaseRoute.tail b ctx n left (dest+n)

theorem route (start : ReleaseRoute.start b count s = .ok ctx t) :
    ReleaseRoute.execute b n count s = (do
      Collect.prepare ctx (AccountView.dataPtr b.pos+53) (ctx+160)
      proceed b ctx n) t := by
  rw [ReleaseRoute.execute,CollectSequence.bind start,ReleaseRoute.paid]
  rw [splitSettle,GovernRole.assoc]
  rfl

def Priced (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) :=
  Ready s p xs len e keys ∧ ∃ v, Loaded s p xs e addr v

structure Market (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) : Prop
    extends Services s p xs len e keys where
  roomRow : 1336 ≤ s.stackSp.toNat
  header : Ready s p xs len e keys → BankReleaseLookup.Header s p xs keys addr
  calls : Ready s p xs len e keys → ∀ ctx t,
    ReleaseRoute.start (layout p xs len) (UInt64.ofNat xs.length) s = .ok ctx t →
    CollectSequence.Addresses t ctx (pp p xs+53) addr

structure Prepared (s t u : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (len ctx : Ptr) (e : Governance.Env) (addr : RiskWire.Keys) (v : Portfolio.Row) : Prop where
  started : ReleaseRoute.start (layout p xs len) (UInt64.ofNat xs.length) s = .ok ctx t
  initial : Started s t p xs len ctx e
  op : Collect.prepare ctx (pp p xs+53) (ctx+160) t = .ok () u
  loaded : Loaded s p xs e addr v
  step : Step s t u p xs ctx e addr v
  totals : CollectAdmission.Totals u ctx [v]
  bank : Frame s u (1288 + (if v.leg.q = 0 then 0 else 48))
  remaining : ReleaseSigned.entry p s = proceed (layout p xs len) ctx (units s p xs len) u

variable (h : Market s p xs len e keys addr)
include h

theorem accepted (ok : ReleaseSigned.entry p s = .ok () post) : Priced s p xs len e keys addr := by
  have ready := necessary h.toProfile ok
  obtain ⟨ctx,t,start,base⟩ := opened h.toServices ready
  have result := BankReleaseRow.checked h.toServices ready base h.roomRow
    (h.header ready) (h.calls ready _ _ start)
  rw [(boundary h.toProfile ready).2,route start,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,op,_⟩ := ok
  exact ⟨ready,(result.committed op).1⟩

theorem priced (valid : Priced s p xs len e keys addr) :
    ∃ ctx t u v, Prepared s t u p xs len ctx e addr v := by
  obtain ⟨ready,loaded⟩ := valid
  obtain ⟨ctx,t,start,base⟩ := opened h.toServices ready
  have result := BankReleaseRow.checked h.toServices ready base h.roomRow
    (h.header ready) (h.calls ready _ _ start)
  obtain ⟨u,op⟩ := result.complete loaded
  obtain ⟨v,good,step⟩ := (result.committed op).2
  refine ⟨ctx,t,u,v,start,base,op,good,step,totals good step,frame base step,?_⟩
  rw [(boundary h.toProfile ready).2,route start]
  exact CollectSequence.bind op _

theorem refused (bad : ¬ Priced s p xs len e keys addr) :
    (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s := by
  cases op : ReleaseSigned.entry p s with
  | err => exact ⟨⟨_,_,rfl⟩,rfl⟩
  | ok value state =>
    cases value
    exact (bad (accepted h op)).elim

end Program.BankReleasePrepare
