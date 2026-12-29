import BankWithdrawalReady

namespace Program.BankWithdrawalTerms
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
open CollectSearch
variable {bs : List Raw}
open BankWithdrawalTable
variable {e : Governance.Env} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}

open BankWithdrawalBook CollectBefore CollectSlot
variable {key : Key} {addr : RiskWire.Keys}
open WithdrawBuffers
variable {bal endBal : Balances} {out : Cross.Stage}
open BankWithdrawalServices BankWithdrawalLayout BankWithdrawalReady
variable (c : Services s p xs len e keys dir map) (busy : ¬ Clear (dataRows s p xs).m)

/- The decision reads only the original accounts, directory, clock
and balance relation. It does not use inspect, portfolio or scalar. -/
def Eligible (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys)
    (bal : Balances) (out : Cross.Stage) (endBal : Balances) :=
  9 ≤ xs.length ∧ xs.length ≤ 73 ∧ 16 ≤ len.toNat ∧
  Shape xs (receiver s p xs len) ∧ BankWithdrawalStart.idle (dataRows s p xs).m ∧
  byte (dataRows s p xs).w 108 = 1 ∧ byte (dataRows s p xs).v 108 = 1 ∧
  WithdrawHost.Valid (dataRows s p xs) (book s s p xs len e dir map)
    (args s p xs len) bal out endBal

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :=
  ∃ bal out endBal, Eligible s p xs len e dir map bal out endBal

def Output (c : Services s p xs len e keys dir map) (post : SvmState)
    (out : Cross.Stage) (endBal : Balances) :=
  WithdrawOutput.Effect (zone (BankWithdrawalServices.table c) keys) s post (layout p xs len)
    (dataRows s p xs) out (units s p xs len) endBal ∧
  WithdrawHost.report (dataRows s p xs) (book s s p xs len e dir map) (args s p xs len) s.slot =
    WithdrawHost.success (dataRows s p xs) out (units s p xs len) s.slot endBal

theorem prepareEq :
    CollectPrepare.prepare (book s t p xs len e dir map) (requestAt s p xs len) =
    CollectPrepare.prepare (book s s p xs len e dir map) (CashDecoded.input (dataRows s p xs)
      (args s p xs len) true) := by
  simp only [CollectPrepare.prepare,book,requestAt]

include c busy in
theorem committed (ok : CashSigned.entry p s = .ok () post) :
    ∃ bal out endBal, Eligible s p xs len e dir map bal out endBal ∧ Output c post out endBal := by
  obtain ⟨_,hi,_,_,t,u,⟨fit,wide,pre⟩,op,last⟩ := BankWithdrawalLimit.occupied c.toProfile busy ok
  have sh := checked c.wire (by have := c.room;omega) fit.1 pre
  have idle := BankWithdrawalRoute.session c.toProfile ok
  have yes := (admission c.toProfile fit.1 sh).iff.mp ⟨_,pre⟩
  have ord := ordinary c.toProfile fit.1 sh yes
  obtain ⟨rec,auth,_⟩ := admitted c fit.1 pre
  obtain ⟨bal,out,prep⟩ := (collected c busy ⟨fit.1,hi⟩ idle pre).mp ⟨_,op⟩
  obtain ⟨endBal,done,effect⟩ := ((payment c busy ⟨fit.1,hi⟩ idle pre op prep).committed last).2
  rw [prepareEq] at prep
  have valid : WithdrawHost.Valid (dataRows s p xs) (book s s p xs len e dir map)
      (args s p xs len) bal out endBal := ⟨rec,prep,auth,done⟩
  exact ⟨bal,out,endBal,⟨fit.1,hi,wide,sh,idle,ord.wallet,ord.vault,valid⟩,
    effect,WithdrawHost.output (b := book s s p xs len e dir map) (BankCashWire.request c.selector wide) busy rfl valid s.slot⟩

end Program.BankWithdrawalTerms
