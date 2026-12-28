import CreateFind

namespace Program.CreateInvoke
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts

/-! Keep the external System call visible in the proof. Successful
creation requires the exact rent debit, a successful CPI and both the
expected length and program owner in the returned account. -/

def build (payer dst sys pid space amount : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 240
  let metas := buf+40
  let infos := buf+72
  let payload := buf+184
  storeU32 payload 0 0
  storeU64 payload 4 amount
  storeU64 payload 12 space
  memcpy (payload+20) pid 32
  CPI.writeMeta metas payer 1 1
  CPI.writeMeta (metas+16) dst 1 1
  CPI.writeAccountInfo infos payer
  CPI.writeAccountInfo (infos+56) dst
  CPI.writeInstruction buf (AccountView.keyPtr sys) metas 2 payload 52
  return buf

def readback (dst pid space rc : Ptr) : SolanaM Unit := do
  SolanaM.require (rc == 0) rc
  Owner.check ((← AccountView.dataLen dst) == space)
  requireKeyEq (AccountView.ownerPtr dst) pid

def returned (u : SvmState) (dst pid space : Ptr) : Prop :=
  u.readU64 (dst+ABI.accDataLenOffset) = space ∧
    readPubkey u (AccountView.ownerPtr dst) = readPubkey u pid

theorem checked (s t : SvmState) (dst pid space rc : Ptr) :
    readback dst pid space rc s = .ok () t ↔ rc = 0 ∧ returned s dst pid space ∧ t = s := by
  simp [readback,bind_ok_iff,require_ok_iff,AccountView.dataLen,
    Owner.check,requireKeyEq_ok_iff,returned,and_assoc]

theorem pureBind {α β : Type} (x : α) (f : α → SolanaM β) :
    ((pure x : SolanaM α) >>= f) = f x := rfl

theorem parts (g d sys pid space seeds : Ptr) :
    Create.invoke g d sys pid space seeds = (do
      let amount ← Create.rent space
      let buf ← build g d sys pid space amount
      let rc ← sysInvokeSignedC buf (buf+72) 2 (seeds+96) 1
      readback d pid space rc : SolanaM Unit) := by
  simp only [build,readback,GovernRole.assoc,pureBind]
  rfl

def Prepared (s w : SvmState) (g d sys pid space buf amount : Ptr) : Prop :=
  ∃ t, Create.rent space s = .ok amount t ∧ build g d sys pid space amount t = .ok buf w

def Called (s post : SvmState) (g d sys pid space seeds amount : Ptr) : Prop :=
  ∃ w buf, Prepared s w g d sys pid space buf amount ∧
    sysInvokeSignedC buf (buf+72) 2 (seeds+96) 1 w = .ok 0 post

theorem issued {s t : SvmState} (g d sys pid space seeds : Ptr) :
    Create.invoke g d sys pid space seeds s = .ok () t ↔
    (∃ amount, Called s t g d sys pid space seeds amount) ∧ returned t d pid space := by
  rw [parts]
  simp only [bind_ok_iff,checked]
  constructor
  · rintro ⟨amount,u,rent,buf,w,build,rc,post,call,rfl,valid,rfl⟩
    exact ⟨⟨amount,w,buf,⟨u,rent,build⟩,call⟩,valid⟩
  · rintro ⟨⟨amount,w,buf,⟨u,rent,build⟩,call⟩,valid⟩
    exact ⟨amount,u,rent,buf,w,build,0,t,call,rfl,valid,rfl⟩

theorem debit {s t : SvmState} {g d sys pid space seeds amount : Ptr}
    (layout : CreateRent.Layout s) (call : Called s t g d sys pid space seeds amount) :
    CreateRent.Supported s.rent space ∧ amount.toNat = rentExemptMinBalance s.rent space.toNat ∧
    amount.toNat = Rent.minimum (CreateRent.schedule s.rent) space.toNat ∧ amount.toNat < 2^53 := by
  obtain ⟨_,_,⟨_,rent,_⟩,_⟩ := call
  have proof := CreateRent.payment layout space
  rw [rent] at proof
  exact ⟨proof.1,proof.2.2⟩

theorem built {s : SvmState} (g d sys pid space amount : Ptr)
    (room : 240 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ pid.toNat)
    (fits : pid.toNat + 32 ≤ 2^64) :
    ∃ w, build g d sys pid space amount s = .ok (s.stackSp-240) w := by
  let buf := s.stackSp-240
  have pos : buf.toNat+240 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (240:Ptr).toNat = 240 by rfl]
    omega
  have start : (buf+184).toNat = buf.toNat+184 := u64_add_ofNat_toNat_noWrap (k := 184) (by omega)
  have dst : (buf+184+20).toNat = (buf+184).toNat+20 := u64_add_ofNat_toNat_noWrap (k := 20) (by omega)
  have span : OwnerBytes.Span (buf+184+20) pid 32 := by
    constructor <;> simp only [show (32:Ptr).toNat = 32 by rfl] <;> omega
  have alloc : stackAlloc 240 s = .ok buf {s with stackSp := buf} := rfl
  simp only [build,Bind.bind,SolanaM.bind,alloc,storeU32,storeU64,rawStoreU32,rawStoreU64,
    OwnerBytes.copyStep _ _ _ _ span]
  exact ⟨_,rfl⟩

theorem prepare {s : SvmState} {pid space : Ptr}
    (layout : CreateRent.Layout s) (supported : CreateRent.Supported s.rent space)
    (room : 264 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ pid.toNat)
    (fits : pid.toNat + 32 ≤ 2^64) (g d sys : Ptr) :
    ∃ w buf amount, Prepared s w g d sys pid space buf amount ∧
      buf.toNat + 264 = s.stackSp.toNat ∧
      amount.toNat = Rent.minimum (CreateRent.schedule s.rent) space.toNat := by
  have proof := CreateRent.payment layout space
  cases h : Create.rent space s with
  | err code t =>
    rw [h] at proof
    exact False.elim (proof.1 supported)
  | ok amount t =>
    rw [h] at proof
    have level := proof.2.1.level
    obtain ⟨w,step⟩ := built g d sys pid space amount (s := t) (by omega) (by omega) fits
    refine ⟨w,t.stackSp-240,amount,⟨_,h,step⟩,?_,proof.2.2.2.1⟩
    rw [u64_sub_toNat_noWrap (by change 240 ≤ _;omega),show (240:Ptr).toNat = 240 by rfl]
    omega

end Program.CreateInvoke
