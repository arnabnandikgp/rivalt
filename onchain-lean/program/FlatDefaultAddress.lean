import FlatDefaultFields
import FlatDefaultSeeds

namespace Program.FlatDefaultAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultData (Data Width)
open FlatDefaultFields
open FlatDefaultSeeds
open AdlPermitSeeds (stateLookup stateKey stateAddress snapshotLookup snapshotKey snapshotAddress)
open GovernCheck (Spec combine asSpec)

abbrev stateCheck (q : Slots) := FlatDefaultAccounts.state q.m q.st q.pid

theorem stateSpec (im : Data s q msg b) (w : Width b) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (stateCheck q s) 88 (stateLookup s q.adl = some b.st.raw.account.key ∧ stateRel b) := by
  have parts : stateCheck q = (stateKey q.adl >>= fun _ => stateFields q) := by
    simp only [stateCheck,FlatDefaultAccounts.state,AdlPermitAccounts.derive,stateKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (stateAddress (q:=q.adl) im.st.key room) fun _ _ fr =>
    asSpec (stateTest (im.later fr) w)

abbrev snapshotCheck (q : Slots) := FlatDefaultAccounts.snapshot q.d q.m q.risk q.pid

theorem snapshotSpec (im : Data s q msg b) (w : Width b) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (snapshotCheck q s) 112 (snapshotLookup s q.adl = some b.risk.raw.account.key ∧ snapshotRel b) := by
  have parts : snapshotCheck q = (snapshotKey q.adl >>= fun _ => snapshotFields q) := by
    simp only [snapshotCheck,FlatDefaultAccounts.snapshot,AdlPermitAccounts.derive,snapshotKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (snapshotAddress (q:=q.adl) im.risk.key room) fun _ _ fr =>
    asSpec (snapshotTest (im.later fr) w)

abbrev settlementCheck (q : Slots) := FlatDefaultAccounts.settlement q.d q.m q.pool q.pid

theorem settlementSpec (im : Data s q msg b) (w : Width b) (room : 104 ≤ s.stackSp.toNat) :
    Spec s (settlementCheck q s) 104 (settlementLookup s q = some b.pool.raw.account.key ∧ settlementRel b) := by
  have parts : settlementCheck q = (settlementKey q >>= fun _ => settlementFields q) := by
    simp only [settlementCheck,FlatDefaultAccounts.settlement,AdlPermitAccounts.derive,settlementKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (settlementAddress (q:=q) im.pool.key room) fun _ _ fr =>
    asSpec (settlementTest (im.later fr) w)

abbrev journalCheck (q : Slots) := FlatDefaultAccounts.journal q.d q.m q.i q.j q.pid

theorem journalSpec (im : Data s q msg b) (w : Width b) (room : 128 ≤ s.stackSp.toNat) :
    Spec s (journalCheck q s) 128 (journalLookup s q = some b.j.raw.account.key ∧ journalRel b) := by
  have parts : journalCheck q = (journalKey q >>= fun _ => journalFields q) := by
    simp only [journalCheck,FlatDefaultAccounts.journal,AdlPermitAccounts.derive,journalKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (journalAddress (q:=q) im.j.key room) fun _ _ fr =>
    asSpec (journalTest (im.later fr) w)

abbrev evidenceCheck (q : Slots) := FlatDefaultAccounts.evidence q.d q.m q.risk q.e q.pid q.ix

theorem evidenceSpec (sel : selected msg) (im : Data s q msg b) (w : Width b) (room : 128 ≤ s.stackSp.toNat) :
    Spec s (evidenceCheck q s) 128 (evidenceLookup s q = some b.e.raw.account.key ∧ evidenceRel msg b) := by
  have parts : evidenceCheck q = (evidenceKey q >>= fun _ => evidenceFields q) := by
    simp only [evidenceCheck,FlatDefaultAccounts.evidence,AdlPermitAccounts.derive,evidenceKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (evidenceAddress (q:=q) im.e.key room) fun _ _ fr =>
    asSpec (evidenceTest sel (im.later fr) w)

end Program.FlatDefaultAddress
