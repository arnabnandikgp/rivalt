import LaneCashRecordFields
import LaneStartBudgetLog

namespace Program.LaneCashBudgetFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
open Governance (field asBytes)
open LaneCashProvisional (root Shape)
open LaneCashOutcome (margin)
open LaneCashEvents (laneRevision marginRevision)
open LaneEndCounter (next)
open LaneCashRevisions (book)
open LaneEndBudgetFields (sliceEq keyField)
open LaneEndField (same len store)
open LaneEndWire (set)
variable {a : Accounts} {n : Nat} {plan : Plan} {slot amount : Ptr}

theorem marginPrefix (h : Shape a) (plan : Plan) (i : Nat) (bound : i+32 ≤ 83) :
    field (margin a plan) i 32 = asBytes (key a.margin i) := by
  have sz := LaneCashProvisional.ms (plan:=plan) h
  have fit : 101+8 ≤ (root a plan).data.length := by omega
  change field (set (root a plan) 101 8 (marginRevision a)) i 32 = _
  rw [← LaneCashClaimTerms.keyAt h i bound plan]
  exact sliceEq (by rw [len fit];omega) (by omega) (same fit (.inl (by omega)))

theorem lanePrefix (size : a.lane.data.length = 191) (i n : Nat) (bound : i+n ≤ 166) :
    field (book a) i n = field a.lane i n := by
  have fit : 166+8 ≤ a.lane.data.length := by omega
  unfold book next
  exact sliceEq (by rw [len fit];omega) (by omega) (same fit (.inl bound))

theorem pair (a : Raw) :
    field a 142 16 = field a 142 8 ++ field a 150 8 := by
  rw [field,show 16 = 8+8 by rfl,List.take_add,List.drop_drop];rfl

theorem budget (h : Shape a) (size : a.lane.data.length = 191)
    (id : key a.lane 46 = a.position.account.key)
    (rev : laneRevision a < 2^64) (cash : amount.toNat = plan.after.cash) (slot : Ptr) :
    LaneStartBudgetLog.payload slot amount a.budget (margin a plan) (book a) =
      LaneCashEvents.budget a plan slot.toNat := by
  have fit : 166+8 ≤ a.lane.data.length := by omega
  have seq : field (book a) 166 8 = encode 8 (laneRevision a) := by
    rw [field,LaneEndEventWord.slice _ _ _ (by unfold book next;rw [len fit];omega)]
    exact congrArg (encode 8) (store fit rev)
  have flag : byte (book a) 190 = byte a.lane 190 := by
    rw [byte,byte,book,next,same fit (.inr (by decide))]
  have pos := (keyField (x:=a.lane) (i:=46) (by omega)).trans (congrArg asBytes id)
  have tag : encode 8 LaneEndBudgetHeader.tag.toNat ++ [7] = [214,121,107,171,3,198,98,182,7] := rfl
  rw [LaneStartBudgetLog.payload,tag,marginPrefix h plan 10 (by decide),h.domain,
    lanePrefix size 42 4 (by decide),lanePrefix size 46 32 (by decide),pos,seq,flag,
    lanePrefix size 142 8 (by decide),lanePrefix size 150 8 (by decide),cash,
    LaneCashEvents.budget,pair,List.append_assoc _ (field a.lane 142 8) (field a.lane 150 8)]
  rfl

end Program.LaneCashBudgetFields
