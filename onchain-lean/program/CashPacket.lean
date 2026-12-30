import CashRoute
import LeanSVM.Verify.CpiInvokeAuto

namespace Program.CashPacket
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CpiInvokeAuto

/-! Materialize the exact TransferChecked instruction before the
runtime takes control. Its four accounts and their order are fixed. -/
structure Views where
  token : Ptr
  src : Ptr
  mint : Ptr
  dst : Ptr
  signer : Ptr

def entries (a : Views) : List MetaEntry :=
  [(a.src,1,0),(a.mint,0,0),(a.dst,1,0),(a.signer,0,1)]

def views (a : Views) : List AccountView := [a.src,a.mint,a.dst,a.signer]

def layout (a : Views) (b g k : Ptr) : CpiBufLayout :=
  ⟨b,b+40,b+104,entries a,views a,g,k⟩

def payload (b n : Ptr) : SolanaM Unit := do
  storeU8 (b+328) 0 12
  storeU64 (b+328) 1 n
  storeU8 (b+328) 9 6

def tables (a : Views) (b g k : Ptr) :=
  marshalLayout .metasFirst (layout a b g k) a.token ⟨b+328,10⟩

def invoke (b g k : Ptr) : SolanaM Unit := do
  let rc ← sysInvokeSignedC b (b+104) 4 g k
  SolanaM.require (rc == 0) rc

theorem metaSeq (a : Views) (p : Ptr) (k : SolanaM Unit) :
    (writeMetasList p (entries a) >>= fun _ => k) = (do
      CPI.writeMeta p a.src 1 0
      CPI.writeMeta (p+16) a.mint 0 0
      CPI.writeMeta (p+32) a.dst 1 0
      CPI.writeMeta (p+48) a.signer 0 1
      k : SolanaM Unit) := by
  simp only [entries,writeMetasList,GovernRole.assoc,CreateInvoke.pureBind,
    UInt64.add_assoc,UInt64.reduceAdd]

theorem infoSeq (a : Views) (p : Ptr) (k : SolanaM Unit) :
    (writeInfosList p (views a) >>= fun _ => k) = (do
      CPI.writeAccountInfo p a.src
      CPI.writeAccountInfo (p+56) a.mint
      CPI.writeAccountInfo (p+112) a.dst
      CPI.writeAccountInfo (p+168) a.signer
      k : SolanaM Unit) := by
  simp only [views,writeInfosList,GovernRole.assoc,CreateInvoke.pureBind,
    UInt64.add_assoc,UInt64.reduceAdd]

theorem fields (a : Views) (b g k : Ptr) :
    tables a b g k = (do
      let ms := b+40
      let is := b+104
      CPI.writeMeta ms a.src 1 0
      CPI.writeMeta (ms+16) a.mint 0 0
      CPI.writeMeta (ms+32) a.dst 1 0
      CPI.writeMeta (ms+48) a.signer 0 1
      CPI.writeAccountInfo is a.src
      CPI.writeAccountInfo (is+56) a.mint
      CPI.writeAccountInfo (is+112) a.dst
      CPI.writeAccountInfo (is+168) a.signer
      CPI.writeInstruction b (AccountView.keyPtr a.token) ms 4 (b+328) 10 : SolanaM Unit) := by
  change (do
    writeMetasList (b+40) (entries a)
    writeInfosList (b+104) (views a)
    CPI.writeInstruction b (AccountView.keyPtr a.token) (b+40) 4 (b+328) 10 : SolanaM Unit) = _
  rw [infoSeq,metaSeq]

theorem split (a : Views) (n g k : Ptr) :
    Cash.issue a.token a.src a.mint a.dst a.signer n g k = (do
      let b ← stackAlloc 344
      payload b n
      tables a b g k
      invoke b g k : SolanaM Unit) := by
  simp only [fields,payload,invoke,GovernRole.assoc]
  rfl

def data (n : Ptr) : Bytes := [12] ++ encode 8 n.toNat ++ [6]

theorem written {s : SvmState} {b : Ptr} (n : Ptr) (size : b.toNat+344 = s.stackSp.toNat) :
    ∃ u, payload b n {s with stackSp := b} = .ok () u ∧
      Output.Span u (b+328) (data n) ∧ CpiScratchFrame b s.stackSp s u := by
  have upper := s.stackSp.toNat_lt
  have offset : (b+328).toNat = b.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have start : EventBuffer.Sized 10 s {s with stackSp := b} (b+328) [] :=
    ⟨by omega,by intro i h;simp at h,fun _ _ => rfl,rfl⟩
  have a := EventBuffer.single start (b+328+0) 12 rfl (by decide)
  have c := EventBuffer.wide a (b+328+1) n rfl (by decide)
  have d := EventBuffer.single c (b+328+9) 6 (by simp [width]) (by simp [width])
  refine ⟨_,rfl,d.bytes,rfl,rfl,rfl,rfl,rfl,rfl,rfl,rfl,?_,rfl⟩
  intro j hj
  rcases hj with lo|hi
  · have addr : ∀ i : Ptr, i.toNat ≤ 9 → (b+328+i).toNat = b.toNat+328+i.toNat := by
      intro i hi
      rw [u64_add_toNat_noWrap (by omega),offset]
    have z := addr 0 (by decide)
    have o := addr 1 (by decide)
    have x := addr 9 (by decide)
    simp only [show (0:Ptr).toNat = 0 by rfl,show (1:Ptr).toNat = 1 by rfl,
      show (9:Ptr).toNat = 9 by rfl] at z o x
    change ((({s with stackSp := b} : SvmState).writeU8 (b+328+0) 12).writeU64
      (b+328+1) n |>.writeU8 (b+328+9) 6).mem j = _
    rw [MemBytes.writeU8_mem_outside _ _ _ _ (by intro e;subst j;omega),
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU8_mem_outside _ _ _ _ (by intro e;subst j;omega)]
  · exact d.keeps j hi

theorem fit {b h : Ptr} (a : Views) (g k : Ptr) (endPos : b.toNat+328 ≤ h.toNat)
    (high : h.toNat ≤ STACK_MEM_HI.toNat) : (layout a b g k).Fits b h := by
  exact CpiBufLayout.Fits.of_metasFirst (entries := entries a) (views := views a)
    (groups := g) (count := k) (Nat.le_refl b.toNat)
    (by simp only [entries,views,List.length_cons,List.length_nil];omega) high (by change 4 ≤ 255;decide) (by change 4 ≤ 255;decide)


def Quiet (op : SolanaM Unit) := ∀ s u, op s = .ok () u → traceOf u = traceOf s

theorem chain {a b : SolanaM Unit} (x : Quiet a) (y : Quiet b) :
    Quiet (a >>= fun _ => b) := by
  intro s t run
  obtain ⟨_,u,f,g⟩ := (bind_ok_iff ..).mp run
  exact (y _ _ g).trans (x _ _ f)

theorem metas (p : Ptr) (es : List MetaEntry) :
    Quiet (writeMetasList p es) := by
  induction es generalizing p with
  | nil =>
    intro s u h
    cases h;rfl
  | cons e es ih =>
    obtain ⟨a,w,f⟩ := e
    apply chain _ (ih (p+16))
    intro s u h
    simp only [CPI.writeMeta,Bind.bind,SolanaM.bind,storeU64,storeU8,rawStoreU64,rawStoreU8] at h
    cases h;rfl

theorem infos (p : Ptr) (es : List AccountView) :
    Quiet (writeInfosList p es) := by
  induction es generalizing p with
  | nil =>
    intro s u h
    cases h;rfl
  | cons e es ih =>
    apply chain _ (ih (p+56))
    intro s u h
    simp only [CPI.writeAccountInfo,AccountView.dataLen,Bind.bind,SolanaM.bind,rawLoadU64,
      rawLoadU8,storeU64,storeU8,rawStoreU64,rawStoreU8] at h
    cases h;rfl

theorem silent (a : Views) (b g k : Ptr) : Quiet (tables a b g k) := by
  change Quiet (do
    writeMetasList (b+40) (entries a)
    writeInfosList (b+104) (views a)
    CPI.writeInstruction b (AccountView.keyPtr a.token) (b+40) 4 (b+328) 10)
  apply chain (metas _ _)
  apply chain (infos _ _)
  intro s u h
  simp only [CPI.writeInstruction,Bind.bind,SolanaM.bind,storeU64,rawStoreU64] at h
  cases h;rfl

structure Packet (s u : SvmState) (a : Views) (n g k b : Ptr) : Prop where
  size : b.toNat+344 = s.stackSp.toNat
  trace : traceOf u = traceOf s
  record : CpiInvokeSpec s u (layout a b g k).call a.token ⟨b+328,10⟩ (entries a) (views a)
  bytes : Output.Span u (b+328) (data n)
  frame : CpiScratchFrame b s.stackSp s u

/-! Tie the external response to the unique state at the syscall.
In particular the runtime contract need not hold with a different
handler, baseline or initial caller slots. -/
def Staged (s u : SvmState) (a : Views) (n g k b : Ptr) :=
  b = s.stackSp-344 ∧ ∃ t, payload b n {s with stackSp := b} = .ok () t ∧
    tables a b g k t = .ok () u

theorem prepare {s : SvmState} {a : Views} (n g k : Ptr) (room : 344 < s.stackSp.toNat)
    (high : s.stackSp.toNat ≤ STACK_MEM_HI.toNat) (live : ∀ v ∈ views a, AccWindow v) :
    ∃ b u, Cash.issue a.token a.src a.mint a.dst a.signer n g k s = invoke b g k u ∧
      Packet s u a n g k b ∧ Staged s u a n g k b := by
  let b := s.stackSp-344
  have size : b.toNat+344 = s.stackSp.toNat := by
    unfold b
    rw [u64_sub_toNat_noWrap (by change 344 ≤ _;omega),show (344:Ptr).toNat = 344 by rfl]
    omega
  have limit := s.stackSp.toNat_lt
  have pos : (b+328).toNat = b.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  obtain ⟨t,init,bytes,fr⟩ := written n size
  obtain ⟨u,tab,valid,done⟩ := marshalLayout_ok .metasFirst (layout a b g k) a.token
    ⟨b+328,10⟩ (fit a g k (by omega) high) fr (Nat.le_refl _) live
  have cut : CpiScratchFrame b (b+328) {t with stackSp := b+328} t :=
    ⟨fr.sp,rfl,rfl,rfl,rfl,rfl,rfl,rfl,fun _ _ => rfl,rfl⟩
  have stable := (marshalLayout_spec (fit a g k (by omega) (by omega)) cut (Nat.le_refl _) live tab).2
  have quiet : traceOf t = traceOf s := by
    simp only [payload,Bind.bind,SolanaM.bind,storeU8,rawStoreU8,storeU64,rawStoreU64] at init
    cases init;rfl
  refine ⟨b,u,?_,⟨size,(silent a b g k _ _ tab).trans quiet,valid,?_,done⟩,rfl,_,init,tab⟩
  · have alloc : stackAlloc 344 s = .ok b {s with stackSp := b} := rfl
    change tables a b g k t = .ok () u at tab
    simp only [CashPacket.split,Bind.bind,SolanaM.bind,alloc,init,tab]
  · intro i hi
    have len : (data n).length = 10 := by simp [data,width]
    have off : (b+328+UInt64.ofNat i).toNat = (b+328).toNat+i :=
      u64_add_ofNat_toNat_noWrap (by omega)
    exact (stable.outside _ (.inr (by omega))).trans (bytes i hi)

end Program.CashPacket
