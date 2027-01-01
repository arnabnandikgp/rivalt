import FirmEnrollStart

namespace Program.FirmEnrollProtocol
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open OwnerScratch
open GovernLookup (protocolArgs protocolResult)

def lookup (p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 72
  storeU64 buf 32 0x676663
  Owner.seed buf 0 (buf+32) 3
  Owner.seed buf 16 (AccountView.dataPtr p+9) 1
  MakerAddress.verify p pid buf 2 40

def check (g q : Ptr) : SolanaM Unit := do
  requireKeyEq (data q+10) (name g) 2001
  SolanaM.require ((← loadU8 (data q) 8) == 7) 6004

theorem parts :
    FirmEnroll.protocol g q pid = (do
      lookup q pid
      check g q : SolanaM Unit) := by
  simp only [lookup,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem derived {k : Key} (im : Address.Stored s (name p) k) (space : 72 ≤ s.stackSp.toNat) :
    Spec s (lookup p pid s) 72 (protocolResult s p pid = some k) := by
  let buf := s.stackSp-72
  have top : buf.toNat + 72 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (72:Ptr).toNat = 72 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 32 0x676663 (by change buf.toNat+32+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+32) 3 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr p+9) 1 (by change buf.toNat+16+16 ≤ _;omega)
  have quiet : traceOf (protocolArgs s p) = traceOf s := by
    simp only [protocolArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 2) (pid := pid) (off := 40) im f1
    (by change buf.toNat+40+32 ≤ _;omega) top quiet

theorem fields (who : Address.Stored s (name g) gov.account.key)
    (im : MakerHeader.Image s q cfg) (size : cfg.data.length = 42) (t : SvmState) :
    check g q s = .ok () t ↔ (key cfg 10 = gov.account.key ∧ byte cfg 8 = 7) ∧ t = s := by
  have stored : AccountImage.KeyAt s (data q+10) (key cfg 10) := AccountImage.asKey im.bytes 10 (by omega)
  have ver : s.mem (data q+8) = byte cfg 8 := AccountImage.asByte im.bytes 8 (by omega)
  simp [check,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    AccountImage.keyEq stored who.bytes.data,and_assoc]
  intro _
  constructor
  · rintro ⟨rfl,h⟩;exact ⟨ver.symm.trans h,rfl⟩
  · rintro ⟨h,rfl⟩;exact ⟨rfl,ver.trans h⟩

theorem spec (who : Address.Stored s (name g) gov.account.key)
    (im : MakerHeader.Image s q cfg) (recOK : FirmWriteRule.record e cfg 42 FirmWriteRule.cfgTag = true)
    (space : 72 ≤ s.stackSp.toNat)
    (response : protocolResult s q pid = e.address [[99,102,103],[byte cfg 9]]) :
    Spec s (FirmEnroll.protocol g q pid s) 72 (FirmWriteRule.permission e gov cfg = true) := by
  rw [parts]
  have lookup := derived (pid := pid) im.info.address space
  rw [response] at lookup
  simp only [FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq] at recOK
  apply GovernCheck.change (combine lookup (fun _ _ fr => asSpec (fields (gov := gov)
    (keyAfter who fr) (MakerHeader.later im fr) recOK.1.2)))
  simp only [FirmWriteRule.permission,Bool.and_eq_true,beq_iff_eq,and_assoc]

theorem quiet (g q pid : Ptr) : BankTrace.Silent (FirmEnroll.protocol g q pid) := by
  rw [parts]
  have silent : BankTrace.Silent (lookup q pid) := fun state =>
    MakerAddress.quiet q pid (state.stackSp-72) 2 40 (protocolArgs state q)
  apply BankTrace.bind silent
  intro
  unfold check
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

end Program.FirmEnrollProtocol
