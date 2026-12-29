import OwnerRoutes

namespace Program.OwnerPosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerScratch Program.Owner

def kind (ma : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr ma
  SolanaM.require ((← loadU8 m 78) == 0 && (← loadU8 m 79) == 0) 6006

def header (ma ip pid : Ptr) : SolanaM Unit := do
  requireNonDup ip 2040
  requireWritable ip 2000
  requireKeyEq (AccountView.ownerPtr ip) pid Err.illegalOwner
  check ((← AccountView.dataLen ip) == 157)
  let p := AccountView.dataPtr ip
  check ((← loadU64 p 0) == 0x3e53b672c047a967)
  requireKeyEq (p + 10) (AccountView.keyPtr ma) Err.invalidSeeds

def address (ma ip pid : Ptr) : SolanaM Unit := do
  let p := AccountView.dataPtr ip
  let buf ← stackAlloc 120
  storeU64 buf 80 0x6f7369
  seed buf 0 (buf + 80) 3
  seed buf 16 (AccountView.keyPtr ma) 32
  seed buf 32 (p + 53) 4
  seed buf 48 (p + 42) 2
  seed buf 64 (p + 9) 1
  check ((← createProgramAddress buf 5 pid (buf + 88)) == 0)
  requireKeyEq (buf + 88) (AccountView.keyPtr ip)

def live (p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 p 8) == 7 && (← loadU8 p 44) == 0) 6005

theorem parts (ma ip pid : Ptr) :
    Owner.requirePosition ma ip pid = (do
      kind ma
      header ma ip pid
      address ma ip pid
      live (AccountView.dataPtr ip) : SolanaM Unit) := by
  simp only [kind,header,address,GovernRole.assoc]
  rfl

def Authorized (s : SvmState) (ma ip pid : Ptr) : Prop :=
  let p := AccountView.dataPtr ip
  s.mem ip = ABI.nonDupMarker ∧ s.readU8 (ip+ABI.accIsWritableOffset) ≠ 0 ∧
  readPubkey s (AccountView.ownerPtr ip) = readPubkey s pid ∧
  s.readU64 (ip+ABI.accDataLenOffset) = 157 ∧ s.readU64 p = 0x3e53b672c047a967 ∧
  readPubkey s (p+10) = readPubkey s (AccountView.keyPtr ma)

theorem headerCheck (s t : SvmState) (ma ip pid : Ptr) :
    header ma ip pid s = .ok () t ↔ Authorized s ma ip pid ∧ t = s := by
  simp [header,Authorized,Owner.check,AccountView.dataLen,bind_ok_iff,OwnerContext.one,
    requireNonDup_ok_iff,requireWritable_ok_iff,requireKeyEq_ok_iff,require_ok_iff,and_assoc]

theorem accepted (s t : SvmState) (ma ip pid : Ptr) :
    Owner.requirePosition ma ip pid s = .ok () t →
      Authorized s ma ip pid ∧ address ma ip pid s = .ok () t := by
  rw [parts]
  simp [bind_ok_iff,OwnerContext.one,kind,live,headerCheck,require_ok_iff,and_assoc]
  grind

def args (s : SvmState) (owner acc : Ptr) : SvmState :=
  let buf := s.stackSp-120
  let a := AccountView.dataPtr acc
  let init := {s with stackSp := buf}
  let t := init.writeU64 (buf+80) 0x6f7369
  let t := pair t buf 0 (buf+80) 3
  let t := pair t buf 16 (AccountView.keyPtr owner) 32
  let t := pair t buf 32 (a+53) 4
  let t := pair t buf 48 (a+42) 2
  pair t buf 64 (a+9) 1

theorem setup (s : SvmState) (owner acc : Ptr) (fits : 120 ≤ s.stackSp.toNat) :
    Below s (args s owner acc) (s.stackSp-120) ∧
    (s.stackSp-120).toNat + (88:Ptr).toNat + 32 ≤ s.stackSp.toNat := by
  let buf := s.stackSp-120
  let a := AccountView.dataPtr acc
  let init := {s with stackSp := buf}
  have sp : buf.toNat + 120 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact fits),show (120:UInt64).toNat = 120 by rfl]; omega
  have start : Below s init buf := ⟨rfl,fun _ _ => rfl⟩
  have p0 := writeWord start 80 0x6f7369 (by change buf.toNat+80+8 ≤ _; omega)
  have p1 := writePair p0 0 (buf+80) 3 (by change buf.toNat+0+16 ≤ _; omega)
  have p2 := writePair p1 16 (AccountView.keyPtr owner) 32 (by change buf.toNat+16+16 ≤ _; omega)
  have p3 := writePair p2 32 (a+53) 4 (by change buf.toNat+32+16 ≤ _; omega)
  have p4 := writePair p3 48 (a+42) 2 (by change buf.toNat+48+16 ≤ _; omega)
  have p5 := writePair p4 64 (a+9) 1 (by change buf.toNat+64+16 ≤ _; omega)
  exact ⟨p5,by change buf.toNat+88+32 ≤ _; omega⟩

def key (s : SvmState) (ma ip pid : Ptr) : Option Key :=
  let buf := s.stackSp-120
  Address.result (createProgramAddress buf 5 pid (buf+88) (args s ma ip)) (buf+88)

theorem checked (s : SvmState) (ma ip pid : Ptr) (x : Key)
    (stored : Address.Stored s (AccountView.keyPtr ip) x) (room : 120 ≤ s.stackSp.toNat) :
    (∃ t, address ma ip pid s = .ok () t) ↔ key s ma ip pid = some x := by
  obtain ⟨pre,space⟩ := setup s ma ip room
  exact Address.check pre 5 pid 88 _ x stored space

theorem kept {s t : SvmState} {ma ip pid : Ptr} (room : 120 ≤ s.stackSp.toNat)
    (ok : address ma ip pid s = .ok () t) :
    Below s t (s.stackSp-120) ∧ OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
  obtain ⟨pre,space⟩ := setup s ma ip room
  have h : checkKey (s.stackSp-120) 5 pid 88 (AccountView.keyPtr ip) (args s ma ip) =
      .ok () t := ok
  refine ⟨checkKeyKeep pre 5 pid 88 _ space t h,?_⟩
  rw [OwnerEvents.checkedAddress h]
  simp only [args,OwnerEvents.pairTrace,OwnerEvents.wordTrace]
  rfl

end Program.OwnerPosition
