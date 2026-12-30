import LaneCashBudgetFields
import LaneStartMovement
import LaneEndLevel

namespace Program.LaneCashMovementFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
open Governance (field asBytes)
open LaneCashProvisional (root Shape)
open LaneCashOutcome (position margin)
open LaneCashEvents (marginRevision)
open LaneEndCounter (next)
open LaneEndField (same len store)
open LaneCashClaimTerms (Terms)
open LaneCashFields (funds)
open LaneCashBudgetFields (marginPrefix)
open FundBuffer (Source)
open AccountView (dataPtr keyPtr)
variable {s : SvmState} {layout : Ptr} {a : Accounts} {plan : Plan} {ma pos : Ptr}

structure Input (s : SvmState) (ma pos : Ptr) (a : Accounts) (plan : Plan) : Prop where
  layout : EventBuffer.Layout s
  distinct : ma ≠ pos
  terms : Terms a plan
  rev : marginRevision a < 2^64
  actor : Source s (keyPtr ma) (asBytes a.margin.account.key)
  target : Source s (keyPtr pos) (asBytes a.position.account.key)
  marginData : Source s (dataPtr ma) (margin a plan).data
  posData : Source s (dataPtr pos) (position a plan).data

theorem size (h : Shape a) (plan : Plan) :
    (margin a plan).data.length = 1698 := by
  rw [← LaneCashRevisions.finalMargin h,next,
    len (by rw [LaneCashProvisional.ms h];decide),LaneCashProvisional.ms h]

theorem name (h : Input s ma pos a plan) (i : Nat) (bound : i+32 ≤ 83) :
    Address.Stored s (dataPtr ma+UInt64.ofNat i) (key a.margin i) := by
  have shape := h.terms.shape
  have sz := size shape plan
  have data : Source s (dataPtr ma+UInt64.ofNat i) (field (margin a plan) i 32) :=
    h.marginData.part i 32 (by omega)
  rw [marginPrefix shape plan i bound] at data
  exact ⟨data.above,data.image⟩

theorem values (h : Input s ma pos a plan) :
    OwnerEmit.Field s (dataPtr ma+101) (UInt64.ofNat (marginRevision a)) ∧
    OwnerEmit.Field s (OwnerEmit.cashAt ma ma 2) (UInt64.ofNat plan.after.free) ∧
    OwnerEmit.Field s (OwnerEmit.cashAt ma pos 2) (UInt64.ofNat plan.after.cash) := by
  have shape := h.terms.shape
  have ms := size shape plan
  have ps := LaneCashCopy.size shape plan
  have rev : 101+8 ≤ (root a plan).data.length := by rw [LaneCashProvisional.ms shape];decide
  have cash : 83+8 ≤ a.margin.data.length := by rw [shape.margin];decide
  have maAt : OwnerEmit.cashAt ma ma 2 = dataPtr ma+83 := by simp [OwnerEmit.cashAt]
  have posAt : OwnerEmit.cashAt ma pos 2 = dataPtr pos+45 := by simp [OwnerEmit.cashAt,h.distinct]
  rw [maAt,posAt]
  exact ⟨LaneEndMovementFields.word (i:=101) h.marginData (by omega) (store rev h.rev),
    LaneEndMovementFields.word (i:=83) h.marginData (by omega)
      ((same rev (.inl (by decide))).trans (store cash h.terms.free)),
    LaneEndMovementFields.word (i:=45) h.posData (by omega) (funds h.terms).1⟩

end Program.LaneCashMovementFields
