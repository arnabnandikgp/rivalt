import LaneStartEvents
import LaneEndAuthority
import FirmEnrollProtocol

namespace Program.LaneStartMarket
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck OwnerScratch
open GovernLookup (marketResult)
variable {s t : SvmState} {m p pid : Ptr} {a ma : Raw} {e : FirmRule.Env}

def marketKey (p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 (AccountView.dataPtr p+42) 4
  Owner.seed buf 32 (AccountView.dataPtr p+9) 1
  MakerAddress.verify p pid buf 3 56

def fields (p m : Ptr) : SolanaM Unit := do
  requireKeyEq (AccountView.dataPtr p+10) (AccountView.dataPtr m+10) 6007
  SolanaM.require ((← loadU8 (AccountView.dataPtr p) 8) == 7) 6007

theorem parts :
    LaneStartAccess.marketBinding p m pid = (do
      marketKey p pid
      fields p m : SolanaM Unit) := by
  simp only [marketKey,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem derived {k : Key} (im : Address.Stored s (name p) k) (space : 88 ≤ s.stackSp.toNat) :
    Spec s (marketKey p pid s) 88 (marketResult s p pid = some k) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 48 0x74656b72616d (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 6 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr p+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (GovernLookup.marketArgs s p) = traceOf s := by
    simp only [GovernLookup.marketArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet

theorem schema (im : MakerHeader.Image s p a) (root : MakerHeader.Image s m ma)
    (size : a.data.length = 83) (ms : ma.data.length = 1698) (t : SvmState) :
    fields p m s = .ok () t ↔ (key a 10 = key ma 10 ∧ byte a 8 = 7) ∧ t = s := by
  have left : AccountImage.KeyAt s (AccountView.dataPtr p+10) (key a 10) :=
    AccountImage.asKey im.bytes 10 (by omega)
  have right : AccountImage.KeyAt s (AccountView.dataPtr m+10) (key ma 10) :=
    AccountImage.asKey root.bytes 10 (by omega)
  have ver : s.mem (AccountView.dataPtr p+8) = byte a 8 := AccountImage.asByte im.bytes 8 (by omega)
  simp [fields,OwnerContext.one,bind_ok_iff,require_ok_iff,requireKeyEq_ok_iff,
    AccountImage.keyEq left right,and_assoc]
  grind

theorem spec (im : MakerHeader.Image s p a) (root : MakerHeader.Image s m ma)
    (size : a.data.length = 83) (ms : ma.data.length = 1698)
    (space : 88 ≤ s.stackSp.toNat)
    (response : marketResult s p pid = e.address (LaneStartWire.marketSeeds a)) :
    Spec s (LaneStartAccess.marketBinding p m pid s) 88
      (e.address (LaneStartWire.marketSeeds a) = some a.account.key ∧
        key a 10 = key ma 10 ∧ byte a 8 = 7) := by
  rw [parts]
  have lookup := derived (pid := pid) im.info.address space
  rw [response] at lookup
  exact combine lookup (fun _ _ fr => asSpec (schema (MakerHeader.later im fr)
    (MakerHeader.later root fr) size ms))

end Program.LaneStartMarket
