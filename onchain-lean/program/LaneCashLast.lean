import LaneCashMovement
import LaneStartEvents

namespace Program.LaneCashLast
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open Governance (asBytes)
open CollectSequence (bind)
open LaneCashSettled (append)
open LaneCashOutcome (margin)
open LaneCashEvents (laneRevision transfer)
open LaneEndCounter (next)
open OwnerTriple (logged)
open LaneCashRevisions (book)
open LaneEndField (len)
open LaneCashFields (funds)
open FundBuffer (Source)
open AccountView (dataPtr keyPtr)
open LaneCashMovementFields (Input)
open LaneEndFinish (kept)
variable {s t u z : SvmState} {b : Ptr} {a : Accounts} {plan : Plan} {req : Request}
    {q : Venue.Tick.Member} {slot amount : Ptr} {ma pos lane : Ptr}

def finish (ma pos lane b amount : Ptr) (into : Bool) : SolanaM Unit := do
  LaneCashMovement.run ma pos amount into
  LaneStart.logBudget b (dataPtr ma) lane (← loadU64 (dataPtr pos) 45)

structure Inputs (s : SvmState) (ma pos lane b : Ptr) (a : Accounts) (plan : Plan) : Prop where
  move : Input s ma pos a plan
  room : 464 < s.stackSp.toNat
  fresh : Source s (dataPtr lane) (book a).data
  laneKey : Source s (keyPtr lane) (asBytes a.lane.account.key)
  budget : Source s b a.budget.data
  laneSize : a.lane.data.length = 191
  budgetSize : a.budget.data.length = 76
  linked : key a.lane 46 = a.position.account.key
  rev : laneRevision a < 2^64

def events (a : Accounts) (req : Request) (plan : Plan) (slot : Ptr) :=
  [transfer a req plan slot.toNat,LaneCashEvents.budget a plan slot.toNat]

theorem ordered (h : Inputs s ma pos lane b a plan) (value : req.amount = amount.toNat) :
    ∃ u, finish ma pos lane b amount req.into s = .ok () u ∧
      traceOf u = traceOf (logged s (events a req plan s.slot)) ∧
      OwnerScratch.Below s u u.stackSp := by
  obtain ⟨t,sent,emit,depth⟩ := LaneCashMovement.send h.move value
  have room := h.room
  have upper := h.move.layout.below
  have aligned := h.move.layout.aligned
  have level : t.stackSp.toNat+240 = s.stackSp.toNat := by
    rw [depth,u64_sub_toNat_noWrap (by change 240 ≤ _;omega),show (240:Ptr).toNat = 240 by rfl]
    omega
  have stamp : t.slot = s.slot := congrArg (fun z => z.2.1) emit.trace
  have low : t.stackSp.toNat ≤ s.stackSp.toNat := by omega
  have frame : OwnerScratch.Below s t t.stackSp := ⟨rfl,emit.keep⟩
  have ms := LaneCashMovementFields.size h.move.terms.shape plan
  have ls : (book a).data.length = 191 := by
    rw [book,next,len (by rw [h.laneSize];decide),h.laneSize]
  have data : LaneEndBudgetLog.Inputs t b (dataPtr ma) lane a.budget (margin a plan) (book a) :=
    ⟨kept h.move.marginData low frame,kept h.fresh low frame,kept h.laneKey low frame,
      kept h.budget low frame,ms,ls,h.budgetSize,by omega,by omega,by omega⟩
  have posIm := (kept h.move.posData low frame).image
  have ps := LaneCashCopy.size h.move.terms.shape plan
  have cash : (t.readU64 (dataPtr pos+45)).toNat = plan.after.cash :=
    (read64 posIm 45 (by omega)).trans (funds h.move.terms).1
  obtain ⟨u,done,log⟩ := LaneStartBudgetLog.run (t.readU64 (dataPtr pos+45)) data
  rw [stamp,LaneCashBudgetFields.budget h.move.terms.shape h.laneSize h.linked h.rev cash] at log
  refine ⟨u,?_,?_,rfl,fun q hi => (log.keep q (by omega)).trans (emit.keep q hi)⟩
  · rw [finish,bind sent,bind (show loadU64 (dataPtr pos) 45 t =
      .ok (t.readU64 (dataPtr pos+45)) t by rfl)]
    exact done
  · rw [log.trace,OwnerEmit.loggedTrace _ emit.trace,LaneCashMovement.payload,append]
    rfl

end Program.LaneCashLast
