import LaneEndMovementFields

namespace Program.LaneEndLogInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndRule Governance
variable {budget : Raw} {y : State} {prior seq : Nat} {ledger : LaneEndCredit.Ledger} {k : Bool}
    (ok : settle (initial budget ma lane pos prior seq ledger) k = some y)
open FundBuffer LaneEndBudgetFields LaneEndField
variable {m l p b : Ptr}
open LaneEndMovementFields
open AccountView (dataPtr keyPtr)

structure Ready (s : SvmState) (b m l p : Ptr) (budget ma lane pos : Raw) (y : State) : Prop where
  room : 464 < s.stackSp.toNat
  under : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  distinct : m ≠ p
  linked : key lane 46 = pos.account.key
  bs : budget.data.length = 76
  ms : ma.data.length = 1698
  ls : lane.data.length = 191
  ps : pos.data.length = 157
  afterM : (writeMargin ma y).data.length = 1698
  afterL : (writeLane lane y).data.length = 191
  actor : Source s (keyPtr m) (asBytes ma.account.key)
  laneKey : Source s (keyPtr l) (asBytes lane.account.key)
  position : Source s (keyPtr p) (asBytes pos.account.key)
  capacity : Source s b (writeBudget budget y).data
  margin : Source s (dataPtr m) (writeMargin ma y).data
  book : Source s (dataPtr l) (writeLane lane y).data
  account : Source s (dataPtr p) (writePos pos y).data

variable (h : Ready s b m l p budget ma lane pos y)
include h ok

theorem movement : OwnerEmit.Inputs s m p m 2
    (record s.slot ma pos (initial budget ma lane pos prior seq ledger) y) := by
  have room := h.room
  have sz := h.afterM
  obtain ⟨rev,cash⟩ := values ok h.ms
  obtain ⟨ps,empty,_,_⟩ := cleared h.ps (LaneEndEffect.capital ok).2.2.1 (LaneEndEffect.capital ok).2.2.2.1
  have unchanged (i : Nat) (endAt : i+32 ≤ 83) :
      Address.Stored s (dataPtr m+UInt64.ofNat i) (key ma i) := by
    have keyEq : key (writeMargin ma y) i = key ma i := by rw [key,key,marginPrefix h.ms y endAt]
    rw [← keyEq]
    exact LaneEndMovementFields.identity h.margin (by omega)
  refine ⟨⟨by omega,h.under,h.aligned⟩,rfl,rfl,rfl,unchanged 10 (by decide),unchanged 42 (by decide),
    ⟨h.position.above,h.position.image⟩,⟨h.actor.above,h.actor.image⟩,
    word (i:=101) h.margin (by omega) rev,?_,?_⟩
  · have atPos : OwnerEmit.cashAt m p 2 = dataPtr p+45 := by
      simp [OwnerEmit.cashAt,h.distinct]
    rw [atPos]
    exact word (i:=45) h.account (by omega) empty
  · have atMargin : OwnerEmit.cashAt m m 2 = dataPtr m+83 := by simp [OwnerEmit.cashAt]
    rw [atMargin]
    exact word (i:=83) h.margin (by omega) cash

end Program.LaneEndLogInput
