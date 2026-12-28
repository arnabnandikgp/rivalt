import ReleaseHost

namespace Program.ReleaseDispatch
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseRoute ReleaseBranch ReleasePayment
variable {s t u v y post : SvmState} {ctx n left right seq rev i width : Ptr} {b : Slots}
    {mode : Mode} {out : Cross.Stage} {change : Venue.Tick.Change} {ledger : Raw}
    {ix : Bytes} {specs : List SerializedAccSpec}

open ReleaseRequest
variable {w : Book} {res : List Raw × List Bytes}
open ReleaseHost

theorem domain (h : Resolved w) : key w.m 10 = w.d.account.key := by
  have ok := h.authorized
  simp only [Venue.Release.authorized,Bool.and_eq_true,beq_iff_eq,and_assoc] at ok
  exact ok.2.2.2.2.2.1

theorem run (h : Resolved w) (req : request ix) :
    Venue.Release.dispatch w.e ix w.accounts = execute w (CashDecoded.amount ix) := by
  obtain ⟨sz,sel⟩ := req
  obtain ⟨_,market⟩ := h.market
  obtain ⟨_,state⟩ := h.state
  obtain ⟨_,risk⟩ := h.risk
  obtain ⟨_,settle⟩ := h.settlement
  have load := h.loaded
  unfold Book.id at market state risk settle load
  have exactKeys : RiskWire.Keys.mk w.keys.market w.keys.state w.keys.risk w.keys.settlement = w.keys := rfl
  simp only [Venue.Release.dispatch,Book.accounts,sz,sel,beq_self_eq_true,h.authorized,
    decide_eq_true h.cap,Bool.and_self,market,state,risk,settle,exactKeys,load,
    decide_eq_true h.fraction,decide_eq_true h.limit,Bool.and_true,
    guard,ite_true,Option.pure_def,Option.bind_eq_bind,Option.bind_some,
    ReleaseHost.execute,ReleaseBalance.payment,TickAfter.held,TickMemberRead.orders,CashDecoded.amount]
  congr 1
  funext _
  cases pay : Venue.Release.payment (word w.p 45) (word w.m 83) (word w.p 137) (UInt64.ofNat (read ix 8 8)) w.x with
  | none => rfl
  | some a =>
      have eq := payout (w := w) (n := UInt64.ofNat (read ix 8 8)) pay
      cases a
      simp only at eq
      subst_vars
      simp only [finish,result,ReleaseFlowResult.events,ReleaseEnd.logs,ReleaseFinish.event,OwnerPay.event,domain h]
      rfl

theorem spec (h : Resolved w) (req : request ix) :
    Venue.Release.dispatch w.e ix w.accounts = some res ↔ decision w (CashDecoded.amount ix) res := by
  rw [run h req,exactResult]

end Program.ReleaseDispatch
