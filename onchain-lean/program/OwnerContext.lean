import OwnerIndex
import LeanSVM.Verify.Specs

namespace Program.OwnerContext
open LeanSVM LeanSVM.Verify Venue Program.Owner Program.OwnerIndex

def header (market pid : Ptr) : SolanaM Unit := do
  marketRecord market pid
  check ((← AccountView.dataLen market) == 83)
  let a := AccountView.dataPtr market
  check ((← loadU64 a 0) == 0x9ac6e30037d5bedb)

def address (market pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr market
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf + 48) 6
  seed buf 16 (a + 42) 4
  seed buf 32 (a + 9) 1
  check ((← createProgramAddress buf 3 pid (buf + 56)) == 0)
  requireKeyEq (buf + 56) (AccountView.keyPtr market)

def eligible (m a : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 46) == 1) 6006
  requireKeyEq (a + 10) (m + 10) 6006

theorem components (m market pid : Ptr) :
    context m market pid = (do
      SolanaM.require ((← loadU8 m 78) == 1) 6006
      header market pid
      address market pid
      eligible m (AccountView.dataPtr market) : SolanaM Unit) := by
  simp only [header,address,GovernRole.assoc]
  rfl

def Header (s : SvmState) (market pid : Ptr) : Prop :=
  s.mem market = ABI.nonDupMarker ∧
  readPubkey s (AccountView.ownerPtr market) = readPubkey s pid ∧
  s.readU64 (market+ABI.accDataLenOffset) = 83 ∧
  s.readU64 (AccountView.dataPtr market) = 0x9ac6e30037d5bedb

def Eligible (start s : SvmState) (m a : Ptr) : Prop :=
  start.readU8 (m+78) = 1 ∧ s.readU8 (a+8) = 7 ∧ s.readU8 (a+46) = 1 ∧
  readPubkey s (a+10) = readPubkey s (m+10)

theorem one (p : Unit → Prop) : (∃ u, p u) ↔ p () := by
  constructor
  · rintro ⟨⟨⟩,proof⟩; exact proof
  · exact fun h => ⟨(),h⟩

theorem headerCheck (s t : SvmState) (market pid : Ptr) :
    header market pid s = .ok () t ↔ Header s market pid ∧ t = s := by
  simp [header,Header,marketRecord,Owner.check,AccountView.dataLen,bind_ok_iff,one,
    requireNonDup_ok_iff,requireKeyEq_ok_iff,require_ok_iff,and_assoc]

theorem eligibleCheck (s t : SvmState) (m a : Ptr) :
    eligible m a s = .ok () t ↔
      (s.readU8 (a+8) = 7 ∧ s.readU8 (a+46) = 1 ∧
        readPubkey s (a+10) = readPubkey s (m+10)) ∧ t = s := by
  simp [eligible,bind_ok_iff,requireKeyEq_ok_iff,require_ok_iff,and_assoc]

theorem contextCheck (s t : SvmState) (m market pid : Ptr) :
    context m market pid s = .ok () t ↔ Header s market pid ∧
      address market pid s = .ok () t ∧ Eligible s t m (AccountView.dataPtr market) := by
  rw [components]
  simp [Eligible,bind_ok_iff,one,require_ok_iff,headerCheck,eligibleCheck,and_assoc]
  grind

theorem authorize (start s : SvmState) (m market pid : Ptr) (raw : CashWire.Raw) (id : UInt32)
    (head : Header start market pid)
    (pda : address market pid start = .ok () s)
    (live : Eligible start s m (AccountView.dataPtr market))
    (im : Readable s m market raw id) (sorted : (Membership.slots raw).Pairwise Membership.before) :
    GovernProof.Success (Owner.attach m market pid start) ↔
      ∃ out, Membership.update raw id = some out :=
  agreement s start m market pid raw id
    ((contextCheck _ _ _ _ _).mpr ⟨head,pda,live⟩) im sorted

theorem refuseContext (start : SvmState) (m market pid : Ptr)
    (failed : ¬ (Header start market pid ∧
       ∃ s, address market pid start = .ok () s ∧ Eligible start s m (AccountView.dataPtr market))) :
    ¬ GovernProof.Success (Owner.attach m market pid start) := by
  rintro ⟨post,ok⟩
  rw [OwnerScan.attachEq] at ok
  obtain ⟨_,_,prep,_⟩ := (bind_ok_iff ..).mp ok
  rw [prepareEq] at prep
  obtain ⟨⟨⟩,s,ctx,_⟩ := (bind_ok_iff ..).mp prep
  obtain ⟨hdr,addr,elig⟩ := (contextCheck ..).mp ctx
  exact failed ⟨hdr,s,addr,elig⟩

end Program.OwnerContext
