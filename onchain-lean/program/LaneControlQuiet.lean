import LaneControlCommit

namespace Program.LaneControlQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRoute
open MakerDynamic (data name)
open GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankOriginal (Unique)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : LaneControlRule.Env} {keys : Nat → Key}

open BankTrace (Silent)
theorem gateSilent (p len : Ptr) (xs : List SerializedAccSpec) : Silent (gate p len xs) := by
  simp only [gate,FirmPublish.headers,GovernRole.assoc]
  exact BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.bind (BankTrace.signature _ _) fun _ =>
    BankTrace.bind (FirmPermitHeader.quiet _ _ _ _) fun _ =>
    BankTrace.bind (FirmPermitHeader.quiet _ _ _ _) fun _ =>
    BankTrace.bind (BankTrace.writable _ _) fun _ =>
    BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.bind (BankTrace.original _ _) fun _ =>
    BankTrace.writable _ _

theorem identitySilent (p len : Ptr) (xs : List SerializedAccSpec) : Silent (identify p len xs) := by
  unfold identify
  exact BankTrace.bind (FirmPermitIdentity.registration _ _ _) fun _ =>
    BankTrace.bind (LaneStartQuiet.linked _ _ _) fun _ =>
    BankTrace.bind (FirmPermitIdentity.lane _ _ _) fun _ =>
    BankTrace.key _ _ _

theorem signerSilent (p len : Ptr) (xs : List SerializedAccSpec) : Silent (signer p len xs) := by
  simp only [signer,LaneControl.find,MakerInit.derive,Owner.check,GovernRole.assoc]
  exact BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (BankActiveQuiet.search _ _ _ _ _) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    fun _ => rfl

theorem digest (p n dst : Ptr) : Silent (LeanSVM.sha256 p n dst) := by
  intro s
  unfold LeanSVM.sha256 sysSha256
  split
  · rfl
  · exact OwnerEvents.bytes _ _ _

theorem silentCode (p d hash : Ptr) : Silent (ProducerCode.verify p d hash) := by
  simp only [ProducerCode.verify,ProducerCode.members,ProducerCode.format,ProducerCode.approved,
    Owner.check,GovernRole.assoc]
  exact BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (digest _ _ _) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.key _ _ _

theorem readySilent (p len : Ptr) (xs : List SerializedAccSpec) : Silent (ready p len xs) := by
  unfold ready LaneControl.prepare
  exact BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (silentCode _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.require _ _

theorem before (p len : Ptr) (xs : List SerializedAccSpec) :
    Silent (LaneControlPrefix.preflight p len xs) := by
  unfold LaneControlPrefix.preflight
  exact BankTrace.bind (gateSilent _ _ _) fun _ =>
    BankTrace.bind (identitySilent _ _ _) fun _ =>
    BankTrace.bind (signerSilent _ _ _) fun _ =>
    BankTrace.bind (readySilent _ _ _) fun _ =>
    fun _ => rfl

theorem compare (a b n out : Ptr) : Silent (sysMemcmp a b n out) := by
  intro s
  unfold sysMemcmp
  split <;> rfl

theorem equal (a b n : Ptr) : Silent (LaneControl.equal a b n) := by
  unfold LaneControl.equal
  exact BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (compare _ _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.require _ _

theorem publication (r l b : Ptr) : Silent (LaneControl.publication r l b) := by
  unfold LaneControl.publication
  exact BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.key _ _ _

theorem verifySilent (p : Ptr) (xs : List SerializedAccSpec) : Silent (verify p xs) := by
  unfold verify LaneControl.terms
  exact BankTrace.bind (publication _ _ _) fun _ =>
    BankTrace.bind (equal _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    equal _ _ _

theorem bump (a i : Ptr) : Silent (Owner.bump a i) := by
  unfold Owner.bump
  exact BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    fun _ => rfl

theorem tail (p : Ptr) (xs : List SerializedAccSpec) :
    Silent (verify p xs >>= fun _ => LaneControl.advance (lane p xs)) := by
  unfold LaneControl.advance
  exact BankTrace.bind (verifySilent _ _) fun _ =>
    BankTrace.bind (bump _ _) fun _ =>
    bump _ _

end Program.LaneControlQuiet
