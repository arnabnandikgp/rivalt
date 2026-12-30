import ObserveApprove
import CreateFresh

namespace Program.ObserveFeed
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage AccountImage

/-! The local profile accepts one oracle program. Reconstruct all
four little-endian owner words and verify the linked feed key. -/

abbrev oracle : Key :=
  0xc13b01d511b55b3dd0141ee4d2fa96f123fc04fee0556850f61783d6b1f85d8d
abbrev tag : Bytes := [150,75,196,146,249,28,174,83]
def seeds (m f : Raw) := [Creation.seed "mark",field f 10 32,field m 42 4]

def Identified (m f : Raw) :=
  key m 47 = f.account.key ∧ f.executable = false ∧ f.account.writable = false ∧
    f.account.program = oracle ∧ f.data.length = 102 ∧ f.data.take 8 = tag

def Trusted (lookup : Derive) (m f : Raw) :=
  Identified m f ∧ lookup (seeds m f) = some (f.account.key,byte f 9)

structure Image (s : SvmState) (mp feed : Ptr) (m f : Raw) : Prop where
  market : BytesAt s mp m.data
  ms : m.data.length = 83
  info : OwnerAdmission.Meta s feed f
  fs : f.data.length = 102
  data : BytesAt s (AccountView.dataPtr feed) f.data
  above : s.stackSp.toNat ≤ (AccountView.dataPtr feed).toNat
  writable : s.readU8 (feed+ABI.accIsWritableOffset) ≠ 0 ↔ f.account.writable = true
  executable : s.readU8 (feed+ABI.accIsExecutableOffset) ≠ 0 ↔ f.executable = true

def inspect (mp feed : Ptr) : SolanaM Unit := do
  requireNonDup feed
  requireKeyEq (mp+47) (AccountView.keyPtr feed) 6016
  let pid := AccountView.ownerPtr feed
  SolanaM.require ((← loadU64 pid 0) == 0xf61783d6b1f85d8d &&
    (← loadU64 pid 8) == 0x23fc04fee0556850 &&
    (← loadU64 pid 16) == 0xd0141ee4d2fa96f1 &&
    (← loadU64 pid 24) == 0xc13b01d511b55b3d &&
    !(← AccountView.isExecutable feed) && !(← AccountView.isWritable feed) &&
    (← AccountView.dataLen feed) == 102) 6016
  SolanaM.require ((← loadU64 (AccountView.dataPtr feed) 0) == 0x53ae1cf992c44b96) 6016

theorem checked {s : SvmState} {mp feed : Ptr} {m f : Raw} (h : Image s mp feed m f) (t : SvmState) :
    inspect mp feed s = .ok () t ↔ Identified m f ∧ t = s := by
  have fs := h.fs
  have ms := h.ms
  have addr : readPubkey s (mp+47) = readPubkey s (AccountView.keyPtr feed) ↔
      key m 47 = f.account.key :=
    keyEq (asKey h.market 47 (by omega)) h.info.address.bytes.data
  have own : KeyAt s (AccountView.ownerPtr feed) f.account.program := h.info.program.bytes.data
  have ex : s.mem (feed+ABI.accIsExecutableOffset) = 0 ↔ f.executable = false := by
    simpa [SvmState.readU8] using not_congr h.executable
  have wr : s.mem (feed+ABI.accIsWritableOffset) = 0 ↔ f.account.writable = false := by
    simpa [SvmState.readU8] using not_congr h.writable
  rw [Identified,← CreateFresh.literal own
    ⟨0xf61783d6b1f85d8d,0x23fc04fee0556850,0xd0141ee4d2fa96f1,0xc13b01d511b55b3d⟩ oracle (by decide)]
  simp [inspect,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireKeyEq_ok_iff,require_ok_iff,
    AccountView.isExecutable,AccountView.isWritable,AccountView.dataLen,h.info.marker,
    OwnerAdmission.readLength h.info 102 fs,fs,ex,wr,addr,tagEq h.data (by omega) 0x53ae1cf992c44b96,
    and_assoc]
  simp only [readPubkey,Pubkey.mk.injEq]
  intro _
  exact ⟨fun ⟨w,x,y,z,no,ro,kind,r⟩ => ⟨no,ro,⟨w,x,y,z⟩,kind,r⟩,
    fun ⟨no,ro,⟨w,x,y,z⟩,kind,r⟩ => ⟨w,x,y,z,no,ro,kind,r⟩⟩

abbrev buf (s : SvmState) := s.stackSp-96
def args (s : SvmState) (mp feed : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let t := OwnerScratch.pair (t.writeU32 (p+48) 0x6b72616d) p 0 (p+48) 4
  let t := OwnerScratch.pair t p 16 (AccountView.dataPtr feed+10) 32
  OwnerScratch.pair t p 32 (mp+42) 4

def search (s : SvmState) (mp feed : Ptr) :=
  let p := buf s
  tryFindProgramAddress p 3 (AccountView.ownerPtr feed) (p+56) (p+88) (args s mp feed)

def result (p : Ptr) (step : SvmStep UInt64) : Option (Key × UInt8) :=
  match step with
  | .err _ _ => none
  | .ok rc u => if rc = 0 then
      some (BitVec.ofNat 256 (decode (pub (readPubkey u (p+56)))),u.readU8 (p+88))
    else none

def find (mp feed : Ptr) : SolanaM Unit := do
  let f := AccountView.dataPtr feed
  let p ← stackAlloc 96
  storeU32 p 48 0x6b72616d
  Owner.seed p 0 (p+48) 4
  Owner.seed p 16 (f+10) 32
  Owner.seed p 32 (mp+42) 4
  SolanaM.require ((← tryFindProgramAddress p 3 (AccountView.ownerPtr feed) (p+56) (p+88)) == 0) 6016
  requireKeyEq (p+56) (AccountView.keyPtr feed) 6016
  SolanaM.require ((← loadU8 p 88) == (← loadU8 f 9)) 6016

theorem parts (mp feed : Ptr) :
    Observe.feedAccount mp feed = (inspect mp feed >>= fun _ => find mp feed) := by
  simp only [inspect,GovernRole.assoc]
  rfl

structure Linked (s : SvmState) (mp feed : Ptr) (m f : Raw) (lookup : Derive) : Prop where
  image : Image s mp feed m f
  address : lookup (seeds m f) = result (buf s) (search s mp feed)
  frame : ∀ u, search s mp feed = .ok 0 u → GovernInput.Frame s u 96

theorem found {s : SvmState} {mp feed : Ptr} {m f : Raw} {lookup : Derive}
    (h : Linked s mp feed m f lookup) (t : SvmState) :
    find mp feed s = .ok () t ↔ lookup (seeds m f) = some (f.account.key,byte f 9) ∧
      search s mp feed = .ok 0 t := by
  have alloc : stackAlloc 96 s = .ok (buf s) {s with stackSp := buf s} := rfl
  have step : find mp feed s =
      match search s mp feed with
      | .ok rc u => (do
          SolanaM.require (rc == 0) 6016
          requireKeyEq (buf s+56) (AccountView.keyPtr feed) 6016
          SolanaM.require ((← loadU8 (buf s) 88) == (← loadU8 (AccountView.dataPtr feed) 9))
            6016 : SolanaM Unit) u
      | .err code u => .err code u := by
    simp only [find,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU32,rawStoreU32,storeU64,rawStoreU64,
      search,args,OwnerScratch.pair]
    cases ret : search s mp feed <;> unfold search args OwnerScratch.pair at ret <;> rw [ret]
  rw [step,h.address]
  cases call : search s mp feed with
  | err => simp [result]
  | ok rc u =>
    by_cases zero : rc = 0
    · subst rc
      have frame := h.frame u call
      have eq := keyEq (Address.resultKey u (buf s+56))
        (GovernInput.keyAfter h.image.info.address frame).bytes.data
      have data := OwnerScratch.keepInput h.image.data h.image.above (GovernInput.below frame)
      have b : u.mem (AccountView.dataPtr feed+9) = byte f 9 :=
        asByte data 9 (by rw [h.image.fs];decide)
      simp [bind_ok_iff,OwnerContext.one,require_ok_iff,requireKeyEq_ok_iff,result,eq,and_assoc]
      grind
    · simp [bind_ok_iff,OwnerContext.one,require_ok_iff,result,zero]

theorem decision {s : SvmState} {mp feed : Ptr} {m f : Raw} {lookup : Derive}
    (h : Linked s mp feed m f lookup) :
    GovernCheck.Spec s (Observe.feedAccount mp feed s) 96 (Trusted lookup m f) := by
  rw [parts]
  apply GovernCheck.before (checked h.image)
  constructor
  · constructor
    · rintro ⟨t,ok⟩
      exact ((found h t).mp ok).1
    · intro addr
      have existsCall : ∃ u, search s mp feed = .ok 0 u := by
        rw [h.address] at addr
        cases step : search s mp feed with
        | err => rw [step] at addr;contradiction
        | ok rc u =>
          rw [step,result] at addr
          split at addr
          · next z => exact ⟨u,by rw [z]⟩
          · contradiction
      obtain ⟨u,call⟩ := existsCall
      exact ⟨u,(found h u).mpr ⟨addr,call⟩⟩
  · intro t ok
    exact h.frame t ((found h t).mp ok).2

end Program.ObserveFeed
