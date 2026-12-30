import LaneControlDecision

namespace Program.LaneControlEffects
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRule (Env bound invoke attempt producer signer target roles reject committed)
open LaneControlWire (payload)
open MakerManageRule (authority valid changed configured)
open LaneControlDepth (advance)
variable {e : Env} {o r l c p d b : Raw} {msg : Bytes}

open LaneControlDecision (decision success)
open LaneControlDepth (room clear)
variable (yes : (attempt e msg (roles o r l c p d b)).success = true)
include yes

theorem updates :
    (attempt e msg (roles o r l c p d b)).rows =
      roles o r (advance l) c p d {b with data := (changed (target b) (payload msg)).data} ∧
    (attempt e msg (roles o r l c p d b)).called = true ∧
    LaneControlRule.committed (attempt e msg (roles o r l c p d b)) = [configured (target b) (payload msg)] := by
  rw [success yes]
  exact ⟨rfl,rfl,rfl⟩

theorem advanceable : l.data.length = 191 ∧ clear l msg ∧ room l := by
  obtain ⟨caller,_,last⟩ := decision.mp yes
  obtain ⟨_,_,_,_,_,_,records,_,_,_,_,_,_,clear⟩ := caller
  simp only [FirmWriteRule.records,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq] at records
  exact ⟨records.2.1.2,clear,last.2⟩

theorem consumption :
    read (advance l).data 142 8 = read l.data 142 8 ∧
    read (advance l).data 150 8 = 0 ∧
    read (advance l).data 174 8 = read l.data 174 8 ∧
    read (advance l).data 182 8 = read l.data 182 8 ∧
    byte (advance l) 190 = byte l 190 := by
  obtain ⟨size,ok,fit⟩ := advanceable yes
  exact (LaneControlDepth.depthOnly size ok fit).2.2.2

theorem stale (book : Raw) :
    (attempt e msg (roles o r (advance l) c p d book)).success = false := by
  obtain ⟨size,ok,fit⟩ := advanceable yes
  have no : (attempt e msg (roles o r (advance l) c p d book)).success ≠ true := by
    intro again
    exact LaneControlDepth.stale size ok fit (advanceable again).2.1
  simpa using no

theorem price (price : Raw) (old : read price.data 42 8 = read b.data 182 8)
    (runtime : MakerRule.Env) (request : Bytes) :
    MakerShape.Valid (changed (target b) (payload msg)).data 190 ∧
    MakerQuoteRule.live runtime request (changed (target b) (payload msg)) price = false := by
  obtain ⟨send,ok,_⟩ := decision.mp yes
  exact LaneControlBook.quality send.2.1 (MakerManageRule.size ok.1) ok.2 price old runtime request

end Program.LaneControlEffects
