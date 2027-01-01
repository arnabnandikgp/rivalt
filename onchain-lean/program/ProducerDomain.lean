import ProducerRoute
import FirmEnrollProtocol

namespace Program.ProducerDomain
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck OwnerScratch
open GovernLookup (domainArgs domainResult)
variable {s t : SvmState} {p pid : Ptr} {a : Raw} {rt : FirmWriteRule.Runtime}

def domainKey (p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6e69616d6f64
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 (AccountView.dataPtr p+10) 2
  Owner.seed buf 32 (AccountView.dataPtr p+9) 1
  MakerAddress.verify p pid buf 3 56

def version (p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 (AccountView.dataPtr p) 8) == 7) 6004

theorem parts :
    ProducerEnroll.domain p pid = (do
      domainKey p pid
      version p : SolanaM Unit) := by
  simp only [domainKey,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem derived {k : Key} (im : Address.Stored s (name p) k) (space : 88 ≤ s.stackSp.toNat) :
    Spec s (domainKey p pid s) 88 (domainResult s p pid = some k) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 48 0x6e69616d6f64 (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 6 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr p+10) 2 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (domainArgs s p) = traceOf s := by
    simp only [domainArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet

theorem schema (im : MakerHeader.Image s p a) (size : a.data.length = 82) (t : SvmState) :
    version p s = .ok () t ↔ byte a 8 = 7 ∧ t = s := by
  have ver : s.mem (AccountView.dataPtr p+8) = byte a 8 := AccountImage.asByte im.bytes 8 (by omega)
  simp [version,bind_ok_iff,require_ok_iff,ver]
  intro _
  exact eq_comm

theorem spec (im : MakerHeader.Image s p a)
    (recOK : FirmWriteRule.record rt.env a 82 LaneEndWire.domainTag = true)
    (space : 88 ≤ s.stackSp.toNat)
    (response : domainResult s p pid = rt.env.address
      [[100,111,109,97,105,110],MakerInitRule.part a.data 10 2,[byte a 9]]) :
    Spec s (ProducerEnroll.domain p pid s) 88 (ProducerRegistration.domain rt a = true) := by
  rw [parts]
  have lookup := derived (pid := pid) im.info.address space
  rw [response] at lookup
  simp only [FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq] at recOK
  apply GovernCheck.change (combine lookup (fun _ _ fr => asSpec (schema (MakerHeader.later im fr)
    recOK.1.2)))
  simp only [ProducerRegistration.domain,Bool.and_eq_true,beq_iff_eq]

theorem quiet (p pid : Ptr) : BankTrace.Silent (ProducerEnroll.domain p pid) := by
  rw [parts]
  have silent : BankTrace.Silent (domainKey p pid) := fun state =>
    MakerAddress.quiet p pid (state.stackSp-88) 3 56 (domainArgs state p)
  apply BankTrace.bind silent
  intro
  unfold version
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

end Program.ProducerDomain
