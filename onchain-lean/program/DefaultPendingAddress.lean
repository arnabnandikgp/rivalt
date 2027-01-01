import DefaultPendingFields

namespace Program.DefaultPendingAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitSeeds
open DefaultPendingFields
open GovernCheck (Spec combine asSpec)

abbrev state (q : Slots) := DefaultPendingAccounts.state q.m q.st q.pid

theorem stateSpec (im : Data s q b) (w : Width b) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (state q s) 88 (stateLookup s (ptrs q) = some b.st.raw.account.key ∧ stateRel b) := by
  have parts : state q = (stateKey (ptrs q) >>= fun _ => stateFields q) := by
    simp only [state,DefaultPendingAccounts.state,AdlPermitAccounts.derive,stateKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (stateAddress (q:=ptrs q) im.st.key room) fun _ _ fr =>
    asSpec (stateTest (im.later fr) w)

abbrev snapshot (q : Slots) := DefaultPendingAccounts.snapshot q.d q.m q.risk q.pid

theorem snapshotSpec (im : Data s q b) (w : Width b) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (snapshot q s) 112 (snapshotLookup s (ptrs q) = some b.risk.raw.account.key ∧ snapshotRel b) := by
  have parts : snapshot q = (snapshotKey (ptrs q) >>= fun _ => snapshotFields q) := by
    simp only [snapshot,DefaultPendingAccounts.snapshot,AdlPermitAccounts.derive,snapshotKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (snapshotAddress (q:=ptrs q) im.risk.key room) fun _ _ fr =>
    asSpec (snapshotTest (im.later fr) w)

end Program.DefaultPendingAddress
