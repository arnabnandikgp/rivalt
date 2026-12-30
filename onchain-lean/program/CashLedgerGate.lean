import CashPrincipal
import RegisterLookup

namespace Program.CashLedgerGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

def inspect (p dp pid : Ptr) : SolanaM Unit := do
  Govern.record p pid 76 0x9b8205a5585c3a7f
  requireWritable p
  requireKeyEq (AccountView.dataPtr p+10) (AccountView.keyPtr dp)
  Owner.check ((← loadU16 (AccountView.dataPtr p) 42) == 0)

def args (s : SvmState) (p dp : Ptr) :=
  let buf := s.stackSp-104
  let l := AccountView.dataPtr p
  let t := {s with stackSp := buf}
  let t := t.writeU32 (buf+64) 0x68736163
  let t := pair t buf 0 (buf+64) 4
  let t := pair t buf 16 (AccountView.dataPtr dp+10) 2
  let t := pair t buf 32 (l+42) 2
  pair t buf 48 (l+9) 1

def answer (s : SvmState) (p dp pid : Ptr) :=
  target (args s p dp) (s.stackSp-104) 4 pid 72

def verify (p dp pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 104
  let l := AccountView.dataPtr p
  storeU32 buf 64 0x68736163
  Owner.seed buf 0 (buf+64) 4
  Owner.seed buf 16 (AccountView.dataPtr dp+10) 2
  Owner.seed buf 32 (l+42) 2
  Owner.seed buf 48 (l+9) 1
  Govern.checkAddress p pid buf 4 (buf+72)

def Ledger (r : Runtime) (d l : Raw) :=
  (Header (CashPrincipal.env r d) l 76 0x9b8205a5585c3a7f ∧ l.account.writable = true ∧
    key l 10 = d.account.key ∧ UInt16.ofNat (Wire.read l.data 42 2) = 0) ∧
    r.derive (.cash (CashPrincipal.id d) 0) (byte l 9) = some l.account.key

variable {s : SvmState} {p dp pid : Ptr} {d l : Raw} {r : Runtime}

theorem addressStep (im : Image s p l) (space : 104 ≤ s.stackSp.toNat) :
    Spec s (verify p dp pid s) 104 (answer s p dp pid = some l.account.key) := by
  let buf := s.stackSp-104
  have top : buf.toNat + 104 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (104:Ptr).toNat = 104 by rfl];omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour start 64 0x68736163 (by change buf.toNat+64+4 ≤ _;omega)
  have f0 := writePair name 0 (buf+64) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr dp+10) 2 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+42) 2 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (AccountView.dataPtr p+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (args s p dp) = traceOf s := by
    simp only [args,pairTrace,shortTrace];rfl
  have room : buf.toNat+(72:Ptr).toNat+32 ≤ s.stackSp.toNat := by change buf.toNat+72+32 ≤ _;omega
  refine ⟨lookup (pid := pid) (n := 4) f3 im room,?_⟩
  intro t ok
  obtain ⟨fr,tr⟩ := kept (p := p) (pid := pid) (n := 4) f3 room quiet ok
  exact ⟨by rw [fr.sp];exact top,fr.keep,tr⟩

theorem checked (im : Image s p l) (sz : l.data.length = 76)
    (domain : Address.Stored s (AccountView.keyPtr dp) d.account.key)
    (prog : Address.Stored s pid r.clearing) (space : 104 ≤ s.stackSp.toNat)
    (addr : r.derive (.cash (CashPrincipal.id d) 0) (byte l 9) = answer s p dp pid) :
    Spec s (Cash.ledgerRecord p dp pid s) 104 (Ledger r d l) := by
  have recCheck (u : SvmState) := GovernInput.record (e := CashPrincipal.env r d) (t := u)
    im prog 76 0x9b8205a5585c3a7f sz (by omega)
  have writable : (¬s.mem (p+ABI.accIsWritableOffset) = 0) ↔ l.account.writable = true := im.writable
  have eq : readPubkey s (AccountView.dataPtr p+10) = readPubkey s (AccountView.keyPtr dp) ↔
      key l 10 = d.account.key := linked im domain 10 (by omega)
  have shard : s.readU16 (AccountView.dataPtr p+42) = UInt16.ofNat (Wire.read l.data 42 2) := by
    rw [← OwnerRead.read16 im.bytes 42 (by omega),UInt16.ofNat_toNat];rfl
  have first (t : SvmState) : inspect p dp pid s = .ok () t ↔
      (Header (CashPrincipal.env r d) l 76 0x9b8205a5585c3a7f ∧ l.account.writable = true ∧
      key l 10 = d.account.key ∧ UInt16.ofNat (Wire.read l.data 42 2) = 0) ∧ t = s := by
    simp [inspect,Owner.check,bind_ok_iff,OwnerContext.one,recCheck,requireWritable_ok_iff,
      requireKeyEq_ok_iff,require_ok_iff,writable,eq,and_assoc]
    grind
  have parts : Cash.ledgerRecord p dp pid = (do inspect p dp pid;verify p dp pid) := by
    simp only [inspect,verify,GovernRole.assoc]
    rfl
  rw [parts,Ledger,addr]
  exact before first (addressStep im space)

end Program.CashLedgerGate
