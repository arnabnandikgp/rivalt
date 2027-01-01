import LaneStartMovement

namespace Program.LaneStartEvents
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartMovement LaneStartFields
open LaneEndWire (writeBudget writeMargin)
open ProducerRegistration (allocated)
open LaneStartWire
open LaneEndFinish (kept)
open AccountView (dataPtr keyPtr)
open Governance (asBytes)
open FundBuffer
open LaneEndRule (State)
open LaneStartRule (allocate)

def finish (b m l p n : Ptr) : SolanaM Unit := do
  Owner.emit m m p n 2
  LaneStart.logBudget b (dataPtr m) l n

structure Inputs (s : SvmState) (rt : FirmWriteRule.Runtime) (b m l p : Ptr)
    (budget ma r k pos lane book price : Raw) (pb lb : UInt8) (y : State) : Prop where
  ready : Ready s m p ma pos k pb y
  bs : budget.data.length = 76
  laneKey : Source s (keyPtr l) (asBytes lane.account.key)
  capacity : Source s b (writeBudget budget y).data
  fresh : Source s (dataPtr l) (cap rt r k pos lane book price lb y.baseLimit).data

variable {s : SvmState} {rt : FirmWriteRule.Runtime} {b m l p n : Ptr}
    {budget ma r k pos lane book price : Raw} {pb lb : UInt8} {y : State}
    {x : LaneStartRule.Capital} {terms : LaneStartRule.Terms}
    {session shard prior seq : Nat} {ledger : LaneEndCredit.Ledger}
    (ok : allocate x terms session shard prior seq ledger = some y)
    (h : Inputs s rt b m l p budget ma r k pos lane book price pb lb y)
include h ok

theorem ordered (paid : n.toNat = y.money.lane) :
    ∃ u, finish b m l p n s = .ok () u ∧
      traceOf u = traceOf (OwnerTriple.logged s
        (logs s.slot ma budget pos (cap rt r k pos lane book price lb y.baseLimit) y)) ∧
      OwnerScratch.Below s u u.stackSp := by
  obtain ⟨t,sent,emit⟩ := OwnerEmit.emitted (inputs ok h.ready)
  change Owner.emit m m p (UInt64.ofNat y.money.lane) 2 s = _ at sent
  rw [← paid,UInt64.ofNat_toNat] at sent
  have depth := movement sent
  have room := h.ready.room
  have upper := h.ready.under
  have aligned := h.ready.aligned
  have level : t.stackSp.toNat+240 = s.stackSp.toNat := by
    rw [depth,u64_sub_toNat_noWrap (by change 240 ≤ _;omega),show (240:Ptr).toNat = 240 by rfl]
    omega
  have stamp : t.slot = s.slot := congrArg (fun z => z.2.1) emit.trace
  have low : t.stackSp.toNat ≤ s.stackSp.toNat := by omega
  have frame : OwnerScratch.Below s t t.stackSp := ⟨rfl,emit.keep⟩
  have size := (LaneStartEffect.lengths h.ready.ks ma r pos book price pb lb y.money.lane y.baseLimit).2
  have ms := (margin ok h.ready.ms).1
  have bs := (LaneEndBudgetFields.capacity h.bs (LaneStartRule.capacity ok).2.2.2.2.2.1).1
  have data : LaneEndBudgetLog.Inputs t b (dataPtr m) l (writeBudget budget y) (writeMargin ma y)
      (cap rt r k pos lane book price lb y.baseLimit) :=
    ⟨kept h.ready.margin low frame,kept h.fresh low frame,kept h.laneKey low frame,
      kept h.capacity low frame,ms,size,bs,by omega,by omega,by omega⟩
  obtain ⟨u,done,log⟩ := LaneStartBudgetLog.run n data
  rw [stamp,LaneStartFields.budget ok h.ready.ms h.bs h.ready.ks _ _ paid] at log
  refine ⟨u,?_,?_,rfl,fun q hi => (log.keep q (by omega)).trans (emit.keep q hi)⟩
  · rw [finish,MakerClock.bind sent]
    exact done
  · rw [log.trace,OwnerEmit.loggedTrace _ emit.trace]
    simp only [OwnerTriple.logged,List.append_assoc]
    rfl

end Program.LaneStartEvents
