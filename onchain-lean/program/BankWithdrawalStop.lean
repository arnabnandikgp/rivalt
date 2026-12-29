import BankWithdrawalAccept

namespace Program.BankWithdrawalStop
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
open BankWithdrawalServices BankWithdrawalLayout
variable (c : Services s p xs len e keys dir map) (busy : ¬ Clear (dataRows s p xs).m)
    (fit : 9 ≤ xs.length ∧ xs.length ≤ 73)
    (idle : BankWithdrawalStart.idle (dataRows s p xs).m)
    (pre : inspect (layout p xs len) s = .ok () t)
include c busy fit idle pre
open BankWithdrawalReady

def Halt (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys)
    (code : Ptr) (post : SvmState) :=
  let a := layout p xs len
  let b := book s t p xs len e dir map
  let n := units s p xs len
  let q := requestAt s p xs len
  let src := dataRows s p xs
  (CollectPrepare.prepare b q = none ∧ portfolio a n (UInt64.ofNat xs.length) t = .err code post) ∨
    ∃ bal out u, CollectPrepare.prepare b q = some (bal,out) ∧
      portfolio a n (UInt64.ofNat xs.length) t = .ok () u ∧
      traceOf u = traceOf (OwnerTriple.logged s out.logs) ∧
      (¬ ∃ endBal, CashEntry.effects bal endBal n true) ∧
      BankCashStop.Stop u u a (staged src out bal) n true code post

omit c busy fit idle pre in
theorem sameTokens (a : Tokens y) (out : Cross.Stage) (bal : Balances) :
    Tokens (staged y out bal) := a

theorem failed (wide : 16 ≤ len.toNat) (err : CashSigned.entry p s = .err code post) :
    Halt s t p xs len e dir map code post := by
  have sh := checked c.wire (by have := c.room;omega) fit.1 pre
  have im := linked c.toProfile fit.1 sh
  have ord := BankWithdrawalOrder.order (BankWithdrawalServices.table c) c.toProfile fit.1 sh
  have check := admission c.toProfile fit.1 sh
  have tokens := (check.iff.mp ⟨_,pre⟩).2.2.2.2.2.2.1
  have view := BankWithdrawalRoute.margin c.toProfile fit.1 pre
  have scan := BankCashRemaining.result c.wire (check.frame _ pre) fit.1 view rfl
    (w := true) (fun _ => idle) c.witnesses.original
  rw [dite_eq_left (BankCashRemaining.original c.witnesses.original)] at scan
  have fit' : Fits xs := ⟨fit.1,by have := fit.2;omega⟩
  rw [BankWithdrawalRoute.route c.toProfile fit' wide pre,BankWithdrawalStart.run,
    SetupDispatch.advance _ scan,ite_eq_left (by rfl)] at err
  cases op : portfolio (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) t with
  | err q z =>
    simp only [Bind.bind,SolanaM.bind,op] at err
    cases err
    refine .inl ⟨?_,op⟩
    apply Option.eq_none_iff_forall_not_mem.mpr
    rintro ⟨bal,out⟩ ok
    obtain ⟨v,yes⟩ := (collected c busy fit idle pre).mpr ⟨bal,out,ok⟩
    rw [op] at yes
    contradiction
  | ok a u =>
    cases a
    simp only [Bind.bind,SolanaM.bind,op] at err
    obtain ⟨bal,out,ok⟩ := (collected c busy fit idle pre).mp ⟨_,op⟩
    obtain ⟨occ,buffers,ready⟩ := inputs c busy fit idle pre
    have space := BankWithdrawalSpace.payout c.toProfile fit.1 c.space pre occ ready op
    have top := Nat.le_trans space.below (by decide : STACK_MEM_HI.toNat ≤ 0x400000000)
    obtain ⟨_,auth,rules⟩ := admitted c fit.1 pre
    have st := WithdrawHandoff.state (ix := args s p xs len) im ord (check.frame _ pre) c.wire.low
      rfl occ buffers rules ready op ok top
    have frame : Frame u u 0 := ⟨rfl,fun _ _ => rfl,rfl⟩
    have rule := CashPayout.transferAt st.images space frame (c.transfer _ _ _ _ pre op ok)
    refine .inr ⟨bal,out,u,ok,op,st.trace,?_,BankCashStop.failed st.images ord.toOrder frame
      (by rw [st.identity];exact auth) (sameTokens tokens out bal) rule err⟩
    intro possible
    obtain ⟨v,yes⟩ := (payment c busy fit idle pre op ok).complete possible
    rw [err] at yes
    contradiction

end Program.BankWithdrawalStop
