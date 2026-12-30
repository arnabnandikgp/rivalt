import LaneCashRevisions
import LaneCashFraction

namespace Program.LaneCashRecordFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request money)
open LaneCashPlan (Plan)
open Governance (Env field asBytes)
open LaneCashHost (placement)
open LaneCashProvisional (Shape)
open LaneCashOutcome (position record)
open LaneCashEvents (revision)
open LaneEndBudgetFields (sliceEq keyField)
open LaneEndField (same len store)
open LaneCashClaimTerms (fromPlan)
open LaneCashFields (fixedPart funds)
variable {a : Accounts} {rows : List Raw} {e : Env} {n : Nat} {plan : Plan} {req : Request}
    {out : Venue.Tick.Change} {loc : Bytes} {oldFrac : Ptr}

theorem location (ok : placement e a rows plan = some out) : out.location.length = 27 := by
  simp [placement,guard,Option.bind_eq_some_iff] at ok
  obtain ⟨_,move,_⟩ := ok
  unfold Venue.Tick.migrate at move
  simp only [Option.bind_eq_bind,Option.bind_eq_some_iff] at move
  obtain ⟨_,_,op⟩ := move
  split at op
  · simp [guard,Option.bind_eq_some_iff] at op
    obtain ⟨_,rfl⟩ := op
    rfl
  split at op
  · simp [guard,Option.bind_eq_some_iff] at op
    obtain ⟨_,rfl⟩ := op
    rfl
  simp [guard,Option.bind_eq_some_iff,Prod.exists] at op
  obtain ⟨_,_,_,_,_,_,_,act⟩ := op
  split at act <;> simp [Option.bind_eq_some_iff,Prod.exists] at act
  · obtain ⟨_,_,rfl⟩ := act
    exact TickRecord.widthLocation ..
  · obtain ⟨_,_,_,_,_,_,_,rfl⟩ := act
    exact TickRecord.widthLocation ..

theorem size (h : Shape a) (length : loc.length = 27) :
    (record a loc).data.length = 124 := by
  have before := TickRecord.size h.execution length
  change (LaneEndWire.set (TickRecord.update a.execution loc) 108 8 (revision a)).data.length = 124
  rw [len (by rw [before];decide),before]

theorem domain (h : Shape a) (length : loc.length = 27) :
    field (record a loc) 42 32 = asBytes a.domain.account.key := by
  have before := TickRecord.size h.execution length
  rw [← h.link,← keyField (by rw [h.execution];decide)]
  apply sliceEq (by rw [size h length];decide) (by rw [h.execution];decide)
  change read (LaneEndWire.set (TickRecord.update a.execution loc) 108 8 (revision a)).data _ _ = _
  rw [same (by rw [before];decide) (.inl (by decide))]
  exact disjointPut _ _ _ _ _ (by rw [length,h.execution];decide) (.inl (by decide))

theorem sequence (h : Shape a) (length : loc.length = 27) (rev : revision a < 2^64) :
    field (record a loc) 108 8 = encode 8 (revision a) := by
  have before := TickRecord.size h.execution length
  rw [field,LaneEndEventWord.slice _ _ _ (by rw [size h length];decide)]
  congr 1
  exact store (a:=TickRecord.update a.execution loc) (i:=108) (n:=8)
    (by rw [before];decide) rev

theorem payload (h : Shape a) (ok : LaneCashPlan.plan e a rows req = some plan)
    (length : loc.length = 27) (rev : revision a < 2^64)
    (prior : oldFrac.toNat = (money a).fraction) :
    LaneCashFraction.payload a.position.account.key (position a plan) (record a loc) oldFrac =
      LaneCashEvents.fraction a plan := by
  have post := LaneCashCopy.size h plan
  have pre := h.position
  apply LaneCashFraction.host
  · exact domain h length
  · rw [← h.market]
    exact sliceEq (by omega) (by omega) (fixedPart h plan 53 4 (by decide) (by decide) (.inl (by decide)))
  · exact sliceEq (by omega) (by omega) (fixedPart h plan 129 8 (by decide) (by decide) (.inr (by decide)))
  · rw [field,LaneEndEventWord.slice _ _ _ (by omega),prior]
    rfl
  · rw [field,LaneEndEventWord.slice _ _ _ (by omega),(funds (fromPlan h ok)).2]
  · exact sequence h length rev

end Program.LaneCashRecordFields
