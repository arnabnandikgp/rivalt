import JournalOpenSpace
import ProducerDomain
import LaneStartMarket
import ActivateInsurance

namespace Program.JournalOpenAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr keyPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}
open GovernInput (keyAfter)
open JournalOpenSpace (Parent)
open GovernCheck (Spec combine asSpec)
open GovernLookup (protocolResult domainResult marketResult)
open OwnerScratch
open ActivateInsurance (insArgs insResult)
variable {k : Key} {m : Ptr} {a b : Row}

def insKey (m p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU32 buf 48 0x736e69
  Owner.seed buf 0 (buf+48) 3
  Owner.seed buf 16 (dataPtr m+42) 4
  Owner.seed buf 32 (dataPtr p+9) 1
  MakerAddress.verify p pid buf 3 56

theorem derived (m : Ptr) (im : Address.Stored s (keyPtr p) k) (space : 88 ≤ s.stackSp.toNat) :
    Spec s (insKey m p pid s) 88 (insResult s m p pid = some k) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour start 48 0x736e69 (by change buf.toNat+48+4 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 3 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (dataPtr m+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (insArgs s m p) = traceOf s := by
    simp only [insArgs,pairTrace,RegisterLookup.fourTrace]
    rfl
  exact MakerAddress.derived (n:=3) (pid:=pid) (off:=56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet

theorem fields (who : Address.Stored s (keyPtr m) b.raw.account.key)
    (im : Parent s p a) (wide : 42 ≤ a.raw.data.length) (t : SvmState) :
    FirmEnrollProtocol.check m p s = .ok () t ↔ tied a b ∧ t = s := by
  have stored : AccountImage.KeyAt s (dataPtr p+10) (key a.raw 10) :=
    AccountImage.asKey im.bytes 10 (by omega)
  have ver : s.mem (dataPtr p+8) = byte a.raw 8 := AccountImage.asByte im.bytes 8 (by omega)
  simp [FirmEnrollProtocol.check,tied,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    require_ok_iff,MakerDynamic.data,MakerDynamic.name,AccountImage.keyEq stored who.bytes.data,and_assoc]
  grind

theorem configSpec (who : Address.Stored s (keyPtr m) b.raw.account.key) (im : Parent s p a)
    (wide : 42 ≤ a.raw.data.length) (room : 72 ≤ s.stackSp.toNat) :
    Spec s (FirmEnroll.protocol m p pid s) 72 (protocolResult s p pid = some a.raw.account.key ∧
      tied a b) := by
  rw [FirmEnrollProtocol.parts]
  exact combine (FirmEnrollProtocol.derived im.key room) fun _ _ f =>
    asSpec (fields (b:=b) (keyAfter who f) (im.later f) wide)

theorem domainSpec (im : Parent s p a) (wide : 82 ≤ a.raw.data.length)
    (room : 88 ≤ s.stackSp.toNat) :
    Spec s (ProducerEnroll.domain p pid s) 88 (domainResult s p pid = some a.raw.account.key ∧
      byte a.raw 8 = 7) := by
  rw [ProducerDomain.parts]
  refine combine (b:=0) (ProducerDomain.derived im.key room) ?_
  intro u _ fr
  apply asSpec
  intro v
  have ver : u.mem (dataPtr p+8) = byte a.raw 8 :=
    AccountImage.asByte (im.later fr).bytes 8 (by omega)
  simp [ProducerDomain.version,bind_ok_iff,require_ok_iff,ver]
  grind

theorem marketSpec (who : Address.Stored s (keyPtr m) b.raw.account.key) (im : Parent s p a)
    (wide : 83 ≤ a.raw.data.length) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (JournalOpen.market m p pid s) 88 (marketResult s p pid = some a.raw.account.key ∧
      tied a b) := by
  have parts : JournalOpen.market m p pid =
      (LaneStartMarket.marketKey p pid >>= fun _ => FirmEnrollProtocol.check m p) := by
    simp only [LaneStartMarket.marketKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (LaneStartMarket.derived im.key room) fun _ _ f =>
    asSpec (fields (b:=b) (keyAfter who f) (im.later f) (by omega))

theorem insuranceSpec (who : Address.Stored s (keyPtr m) b.raw.account.key) (im : Parent s p a)
    (wide : 92 ≤ a.raw.data.length) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (JournalOpen.insurance m p pid s) 88 (insResult s m p pid = some a.raw.account.key ∧
      tied a b) := by
  have parts : JournalOpen.insurance m p pid =
      (insKey m p pid >>= fun _ => FirmEnrollProtocol.check m p) := by
    simp only [insKey,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (derived m im.key room) fun _ _ f =>
    asSpec (fields (b:=b) (keyAfter who f) (im.later f) (by omega))

end Program.JournalOpenAddress
