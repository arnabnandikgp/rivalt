import CohortCloseFields

namespace Program.CohortCloseAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitSeeds
open CohortCloseFields
open AdlPermitFields (Data Width stateRel isolatedRel layoutRel)
open GovernCheck (Spec combine asSpec)

abbrev state (q : Slots) := CohortCloseAccounts.state q.m q.st q.pid

theorem stateSpec (im : Data s q b) (w : Width b) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (state q s) 88 (stateLookup s q = some b.st.raw.account.key ∧ stateRel b) := by
  have parts : state q = (stateKey q >>= fun _ => stateFields q) := by
    simp only [state,CohortCloseAccounts.state,AdlPermitAccounts.derive,stateKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (stateAddress (q:=q) im.st.key room) fun _ _ fr =>
    asSpec (stateTest (im.later fr) w)

abbrev margin (q : Slots) := CohortCloseAccounts.margin q.d q.ma q.pid

theorem marginSpec (im : Data s q b) (w : Width b) (room : 104 ≤ s.stackSp.toNat) :
    Spec s (margin q s) 104 (marginLookup s q = some b.ma.raw.account.key ∧ marginRel b) := by
  have parts : margin q = (marginKey q >>= fun _ => marginFields q) := by
    simp only [margin,CohortCloseAccounts.margin,OrderStart.marginKey,marginKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (marginAddress (q:=q) im.ma.key room) fun _ _ fr =>
    asSpec (marginTest (im.later fr) w)

abbrev isolated (q : Slots) := CohortCloseAccounts.isolated q.m q.ma q.ip q.pid

theorem isolatedSpec (im : Data s q b) (w : Width b) (room : 120 ≤ s.stackSp.toNat) :
    Spec s (isolated q s) 120 (isolatedLookup s q = some b.ip.raw.account.key ∧ isolatedRel b) := by
  have parts : isolated q = (isolatedKey q >>= fun _ => isolatedFields q) := by
    simp only [isolated,CohortCloseAccounts.isolated,AdlPermitAccounts.derive,isolatedKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (isolatedAddress (q:=q) im.ip.key room) fun _ _ fr =>
    asSpec (isolatedTest (im.later fr) w)

abbrev layout (q : Slots) := CohortCloseAccounts.layout q.d q.m q.l q.pid

theorem layoutSpec (im : Data s q b) (w : Width b) (room : 96 ≤ s.stackSp.toNat) :
    Spec s (layout q s) 96 (layoutLookup s q = some b.l.raw.account.key ∧ layoutRel b) := by
  have parts : layout q = (layoutKey q >>= fun _ => layoutFields q) := by
    simp only [layout,CohortCloseAccounts.layout,AdlPermitAccounts.derive,layoutKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (layoutAddress (q:=q) im.l.key room) fun _ _ fr =>
    asSpec (layoutTest (im.later fr) w)

abbrev execution (q : Slots) := CohortCloseAccounts.execution q.d q.ip q.r q.pid

theorem executionSpec (im : Data s q b) (w : Width b) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (execution q s) 88 (executionLookup s q = some b.r.raw.account.key ∧ executionRel b) := by
  have parts : execution q = (executionKey q >>= fun _ => executionFields q) := by
    simp only [execution,CohortCloseAccounts.execution,AdlPermitAccounts.derive,executionKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (executionAddress (q:=q) im.r.key room) fun _ _ fr =>
    asSpec (executionTest (im.later fr) w)

abbrev snapshotCheck (q : FlatDefaultWire.Slots) := CohortCloseAccounts.snapshot q.d q.m q.risk q.pid

theorem snapshotSpec {b : FlatDefaultRule.Bundle} {q : FlatDefaultWire.Slots}
    (im : FlatDefaultData.Data s q msg b) (w : FlatDefaultData.Width b) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (snapshotCheck q s) 112 (snapshotLookup s q.adl = some b.risk.raw.account.key ∧ FlatDefaultFields.snapshotRel b) := by
  have parts : snapshotCheck q = (snapshotKey q.adl >>= fun _ => snapshotFields q) := by
    simp only [snapshotCheck,CohortCloseAccounts.snapshot,AdlPermitAccounts.derive,snapshotKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (snapshotAddress (q:=q.adl) im.risk.key room) fun _ _ fr =>
    asSpec (snapshotTest (im.later fr) w)

end Program.CohortCloseAddress
