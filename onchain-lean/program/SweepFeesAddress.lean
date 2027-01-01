import SweepFeesInit
import TopUpInsuranceAddress
import CashVaultGate
import ActivateLaneKey

namespace Program.SweepFeesAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame keyAfter)
open GovernCheck (Spec combine asSpec target)
open JournalOpenSpace (Parent)
open OwnerScratch
variable {r owner : Row} {a k l m d : Ptr} {x : Key}

def fields (a k : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr a+10) (keyPtr k) 2001
  SolanaM.require ((← loadU8 (dataPtr a) 8) == 7 && (← loadU16 (dataPtr a) 42) == 0) 6004

theorem matchesFields (im : Parent s a r)
    (id : Address.Stored s (keyPtr k) owner.raw.account.key) (wide : 44 ≤ r.raw.data.length)
    (t : SvmState) : fields a k s = .ok () t ↔ tied r owner ∧ t = s := by
  have v : s.mem (dataPtr a+8) = byte r.raw 8 := AccountImage.asByte im.bytes 8 (by omega)
  have rel : readPubkey s (dataPtr a+10) = readPubkey s (keyPtr k) ↔
      key r.raw 10 = owner.raw.account.key := AccountImage.keyEq (AccountImage.asKey im.bytes 10 (by omega)) id.bytes.data
  have zero : s.readU16 (dataPtr a+42) = 0 ↔ Wire.read r.raw.data 42 2 = 0 := by
    have seen : (s.readU16 (dataPtr a+42)).toNat = Wire.read r.raw.data 42 2 :=
      OwnerRead.read16 im.bytes 42 wide
    rw [←UInt16.toNat_inj,seen];rfl
  simp [fields,bind_ok_iff,requireKeyEq_ok_iff,OwnerContext.one,loadU8,rawLoadU8,SvmState.readU8,
    loadU16,rawLoadU16,require_ok_iff,tied,rel,v,zero,and_assoc]

def verify (l d pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 104
  storeU32 buf 64 0x68736163
  Owner.seed buf 0 (buf+64) 4
  Owner.seed buf 16 (dataPtr d+10) 2
  Owner.seed buf 32 (dataPtr l+42) 2
  Owner.seed buf 48 (dataPtr l+9) 1
  SweepFees.address l pid buf 4 (buf+72)

theorem cash (id : Address.Stored s (keyPtr l) x) (room : 104 ≤ s.stackSp.toNat) :
    Spec s (verify l d pid s) 104 (CashLedgerGate.answer s l d pid = some x) := by
  let p := s.stackSp-104
  have level : p.toNat+104 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by exact room),show (104:Ptr).toNat = 104 by rfl];omega
  have init : Below s {s with stackSp := p} p := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour init 64 0x68736163 (by change p.toNat+64+4 ≤ _;omega)
  have f0 := writePair name 0 (p+64) 4 (by change p.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (dataPtr d+10) 2 (by change p.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (dataPtr l+42) 2 (by change p.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (dataPtr l+9) 1 (by change p.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (CashLedgerGate.args s l d) = traceOf s := by
    simp only [CashLedgerGate.args,pairTrace,shortTrace];rfl
  exact MakerAddress.derived (n:=4) (pid:=pid) (off:=72) id f3
    (by change p.toNat+72+32 ≤ _;omega) level quiet

theorem cashChecked (im : Parent s q.l b.l)
    (id : Address.Stored s (keyPtr q.d) b.d.raw.account.key) (wide : 76 ≤ b.l.raw.data.length)
    (room : 104 ≤ s.stackSp.toNat)
    (service : CashLedgerGate.answer s q.l q.d q.pid = rt.env.derive (cashSeeds b)) :
    Spec s (SweepFees.ledger q.d q.l q.pid s) 104 (ledger rt b) := by
  have parts : SweepFees.ledger q.d q.l q.pid = (do fields q.l q.d; verify q.l q.d q.pid) := by
    simp only [SweepFees.ledger,fields,verify,GovernRole.assoc]
  rw [parts,ledger,←service]
  exact GovernCheck.before (matchesFields im id (by omega)) (cash im.key room)

def derive (m a pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU32 buf 64 0x656566
  storeU16 buf 76 0
  Owner.seed buf 0 (buf+64) 3
  Owner.seed buf 16 (dataPtr m+42) 4
  Owner.seed buf 32 (buf+76) 2
  Owner.seed buf 48 (dataPtr a+9) 1
  SweepFees.address a pid buf 4 (buf+80)

theorem fee (id : Address.Stored s (keyPtr a) x) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (derive m a pid s) 112 (ActivateLaneKey.result s m a pid false = some x) := by
  have level := ActivateLaneKey.level room
  have quiet : traceOf (ActivateLaneKey.args s m a false) = traceOf s := rfl
  exact MakerAddress.derived (n:=4) (pid:=pid) (off:=80) id
    (ActivateLaneKey.written room m a false)
    (by change (ActivateLaneKey.buf s).toNat+80+32 ≤ _;omega) level quiet

theorem feeChecked (im : Parent s q.f b.f)
    (id : Address.Stored s (keyPtr q.m) b.m.raw.account.key) (wide : 69 ≤ b.f.raw.data.length)
    (room : 112 ≤ s.stackSp.toNat)
    (service : ActivateLaneKey.result s q.m q.f q.pid false = rt.env.derive (marketSeeds b)) :
    Spec s (SweepFees.fees q.m q.f q.pid s) 112 (fees rt b) := by
  have parts : SweepFees.fees q.m q.f q.pid = (do derive q.m q.f q.pid; fields q.f q.m) := by
    simp only [SweepFees.fees,derive,fields,GovernRole.assoc]
  rw [parts,fees,←service]
  refine combine (b:=0) (fee im.key room) ?_
  intro u _ f
  exact asSpec (matchesFields (im.later f) (keyAfter id f) (by omega))

end Program.SweepFeesAddress
