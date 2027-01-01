import AdlPermitFields

namespace Program.AdlPermitAddress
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
open AdlPermitFields
open GovernCheck (Spec combine asSpec)

abbrev state (q : Slots) := AdlPermitAccounts.state q.m q.st q.pid

theorem stateSpec (im : Data s q b) (w : Width b) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (state q s) 88 (stateLookup s q = some b.st.raw.account.key ∧ stateRel b) := by
  have parts : state q = (stateKey q >>= fun _ => stateFields q) := by
    simp only [state,AdlPermitAccounts.state,AdlPermitAccounts.derive,stateKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (stateAddress (q:=q) im.st.key room) fun _ _ fr =>
    asSpec (stateTest (im.later fr) w)

abbrev guardian (q : Slots) := AdlPermitAccounts.guardian q.g q.d q.m q.role q.pid

theorem guardianSpec (im : Data s q b) (w : Width b) (room : 136 ≤ s.stackSp.toNat) :
    Spec s (guardian q s) 136 (guardianLookup s q = some b.role.raw.account.key ∧ guardianRel b) := by
  have parts : guardian q = (guardianKey q >>= fun _ => guardianFields q) := by
    simp only [guardian,AdlPermitAccounts.guardian,AdlPermitAccounts.derive,guardianKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (guardianAddress (q:=q) im.role.key room) fun _ _ fr =>
    asSpec (guardianTest (im.later fr) w)

abbrev snapshot (q : Slots) := AdlPermitAccounts.snapshot q.d q.m q.risk q.pid

theorem snapshotSpec (im : Data s q b) (w : Width b) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (snapshot q s) 112 (snapshotLookup s q = some b.risk.raw.account.key ∧ snapshotRel b) := by
  have parts : snapshot q = (snapshotKey q >>= fun _ => snapshotFields q) := by
    simp only [snapshot,AdlPermitAccounts.snapshot,AdlPermitAccounts.derive,snapshotKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (snapshotAddress (q:=q) im.risk.key room) fun _ _ fr =>
    asSpec (snapshotTest (im.later fr) w)

abbrev evidence (q : Slots) := AdlPermitAccounts.evidence q.d q.m q.risk q.e q.pid

theorem evidenceSpec (im : Data s q b) (w : Width b) (room : 128 ≤ s.stackSp.toNat) :
    Spec s (evidence q s) 128 (evidenceLookup s q = some b.e.raw.account.key ∧ evidenceRel b) := by
  have parts : evidence q = (evidenceKey q >>= fun _ => evidenceFields q) := by
    simp only [evidence,AdlPermitAccounts.evidence,AdlPermitAccounts.derive,evidenceKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (evidenceAddress (q:=q) im.e.key room) fun _ _ fr =>
    asSpec (evidenceTest (im.later fr) w)

abbrev margin (q : Slots) := AdlPermitAccounts.margin q.d q.ma q.pid

theorem marginSpec (im : Data s q b) (w : Width b) (room : 104 ≤ s.stackSp.toNat) :
    Spec s (margin q s) 104 (marginLookup s q = some b.ma.raw.account.key ∧ marginRel b) := by
  have parts : margin q = (marginKey q >>= fun _ => marginFields q) := by
    simp only [margin,AdlPermitAccounts.margin,OrderStart.marginKey,marginKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (marginAddress (q:=q) im.ma.key room) fun _ _ fr =>
    asSpec (marginTest (im.later fr) w)

abbrev isolated (q : Slots) := AdlPermitAccounts.isolated q.m q.ma q.ip q.pid

theorem isolatedSpec (im : Data s q b) (w : Width b) (room : 120 ≤ s.stackSp.toNat) :
    Spec s (isolated q s) 120 (isolatedLookup s q = some b.ip.raw.account.key ∧ isolatedRel b) := by
  have parts : isolated q = (isolatedKey q >>= fun _ => isolatedFields q) := by
    simp only [isolated,AdlPermitAccounts.isolated,AdlPermitAccounts.derive,isolatedKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (isolatedAddress (q:=q) im.ip.key room) fun _ _ fr =>
    asSpec (isolatedTest (im.later fr) w)

abbrev layout (q : Slots) := AdlPermitAccounts.layout q.d q.m q.l q.pid

theorem layoutSpec (im : Data s q b) (w : Width b) (room : 96 ≤ s.stackSp.toNat) :
    Spec s (layout q s) 96 (layoutLookup s q = some b.l.raw.account.key ∧ layoutRel b) := by
  have parts : layout q = (layoutKey q >>= fun _ => layoutFields q) := by
    simp only [layout,AdlPermitAccounts.layout,AdlPermitAccounts.derive,layoutKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (layoutAddress (q:=q) im.l.key room) fun _ _ fr =>
    asSpec (layoutTest (im.later fr) w)

abbrev execution (q : Slots) := AdlPermitAccounts.execution q.d q.m q.ip q.r q.pid

theorem executionSpec (im : Data s q b) (w : Width b) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (execution q s) 88 (executionLookup s q = some b.r.raw.account.key ∧ executionRel b) := by
  have parts : execution q = (executionKey q >>= fun _ => executionFields q) := by
    simp only [execution,AdlPermitAccounts.execution,AdlPermitAccounts.derive,executionKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (executionAddress (q:=q) im.r.key room) fun _ _ fr =>
    asSpec (executionTest (im.later fr) w)

end Program.AdlPermitAddress
