import BankReleasePoolWrite

namespace Program.BankReleaseEffects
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

theorem requestBytes (selector : Selector s p xs len) (wide : 16 ≤ len.toNat) :
    ReleaseRoute.request (BankCashWire.args s p xs len) := by
  rw [ReleaseRoute.request,BankCashWire.args,List.length_take,List.take_take]
  have size : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  exact ⟨by omega,selector⟩

/-- A tail receipt names bytes in the actual serialized input. Scratch
above the local context may have been used by admission. -/
structure Effects (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (keys : Nat → Key) (addr : RiskWire.Keys) (v : Portfolio.Row)
    (left right : Ptr) (mode : Mode) (c : Venue.Tick.Change) (out : Cross.Stage)
    (seq rev : Ptr) (cashOut : Raw) : Prop where
  admitted : Admitted s p xs len e keys addr v left right
  decision : ReleaseRequest.accepts (request s p xs e addr v) (units s p xs len)
    left right c out seq rev cashOut
  host : Venue.Release.dispatch e (BankCashWire.args s p xs len) (records s p xs) =
    some (ReleaseRequest.result (request s p xs e addr v) (units s p xs len) left right c out seq rev cashOut)
  balances : ReleaseReceipt.balances (request s p xs e addr v) (units s p xs len) left right cashOut
  complete : Cross.accountSet (witnesses s p xs) out.used = true
  pool : Pool post (witnesses s p xs) addr v out (BankReleaseLocator.ptr p xs keys addr.settlement)
  pages : pageImages mode post (planAt s p xs e addr v left) out
  other : ∀ k : Key, k ≠ addr.settlement → k ∉ ReleaseReorder.names mode →
    RiskWire.lookup out.remaining k = RiskWire.lookup (witnesses s p xs) k
  record : BytesAt post (recAt p xs) (ReleaseRevision.record (rows s p xs).exec c.location seq).data
  parent : BytesAt post (margin p xs) (ReleasePayStore.parent (rows s p xs).margin right rev).data
  position : BytesAt post (pp p xs) (ReleaseFlowResult.position (rows s p xs).pos v left).data
  ledger : BytesAt post (BankReleaseLocator.ledger p xs) cashOut.data
  trace : traceOf post = traceOf (OwnerTriple.logged s
    (ReleaseRequest.result (request s p xs e addr v) (units s p xs len) left right c out seq rev cashOut).2)
  unchanged : Unchanged s post p xs keys addr v mode

variable {b : ReleaseRoute.Slots} {n : Ptr} {o m ip l : Raw} {plan : ReleaseBranch.Plan}

theorem projected (input : ReleaseFlow.Input fin b ctx plan mode o m ip l addr v)
    (result : ReleaseFlowTail.Post fin post b ctx n left right plan mode o m ip l addr v change out seq rev cashOut) :
    ReleaseFlowResult.Receipt fin post b ctx n left right plan mode o m ip l addr v change out seq rev cashOut := by
  obtain ⟨_,row,last⟩ := result.progress
  refine ⟨result.accepted,?_,ReleaseFlowWrite.poolImage input result,ReleaseFlowBank.unrelated input result,
    last.record,last.margin,?_,last.cash,?_,ReleaseFlowWrite.fixed input result⟩
  · cases mode with
    | inactive => trivial
    | indexed a dest cap =>
      obtain ⟨r,q,fromKey,toKey,_,first,second,account⟩ := last.pages
      exact ⟨r,q,(ReleaseFlowBank.unchanged row _ (Ne.symm input.distinct.1)).trans fromKey,
        (ReleaseFlowBank.unchanged row _ (Ne.symm input.distinct.2)).trans toKey,first,second,account⟩
  · rw [ReleaseFlowResult.position,← ReleaseSlot.host input.cash.ps]
    exact last.position
  · refine last.trace.trans ((ReleaseFlowResult.append _ row.trace).trans ?_)
    simp [ReleaseFlowResult.events,ReleaseEnd.logs,OwnerTriple.logged,ReleaseFinish.event,OwnerPay.event,
      ReleaseSlot.settledPosition]

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem final (input : BankReleaseReady.Input s fin p xs len ctx e addr v left mode)
    (result : Post s fin post p xs len ctx e addr v left right mode change out seq rev cashOut) :
    Effects s post p xs len e keys addr v left right mode change out seq rev cashOut := by
  have ok := projected input result
  have host := resolved start.ready start.pass.prep.loaded start.pass.allowed (h.derived start.ready)
  have yes : ReleaseRequest.accepts (request s p xs e addr v) (units s p xs len)
      left right change out seq rev cashOut := ⟨start.gate.2.1,start.gate.1,ok.accepted⟩
  have quiet := (bank h.toRuntimePages start).trace
  refine ⟨start.admitted,yes,?_,ReleaseReceipt.accounted start.gate.1 ok.accepted.2.2.1 input.row.size,
    ok.accepted.2.1.2,BankReleasePoolWrite.pool h start input result,ok.pages,ok.others,ok.record,
    ok.margin,ok.pos,ok.cash,ok.trace.trans (ReleaseFlowResult.append _ quiet),
    BankReleaseFixed.fixed h start input result⟩
  rw [← BankReleaseSnapshot.accounts (e := e) (addr := addr) (v := v) start.ready.1.1]
  exact (ReleaseDispatch.spec host (requestBytes h.selector start.ready.2.1)).mpr
    ⟨left,right,change,out,seq,rev,cashOut,yes,rfl⟩

end Program.BankReleaseEffects
