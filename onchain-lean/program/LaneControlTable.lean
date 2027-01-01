import LaneControlPayload

namespace Program.LaneControlTable
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CpiInvokeAuto
structure Views where
  producer : Ptr
  owner : Ptr
  ctrl : Ptr
  book : Ptr

def entries (a : Views) : List MetaEntry :=
  [(a.owner,0,1),(a.ctrl,0,1),(a.book,1,0)]

def views (a : Views) : List AccountView := [a.owner,a.ctrl,a.book]

def layout (a : Views) (b g : Ptr) : CpiBufLayout :=
  ⟨b,b+40,b+88,entries a,views a,g,1⟩

def tables (a : Views) (b g msg : Ptr) :=
  marshalLayout .metasFirst (layout a b g) a.producer ⟨msg,485⟩

def invoke (b g : Ptr) : SolanaM Unit := do
  let rc ← sysInvokeSignedC b (b+88) 3 g 1
  SolanaM.require (rc == 0) rc

theorem metaSeq (a : Views) (p : Ptr) (k : SolanaM Unit) :
    (writeMetasList p (entries a) >>= fun _ => k) = (do
      CPI.writeMeta p a.owner 0 1
      CPI.writeMeta (p+16) a.ctrl 0 1
      CPI.writeMeta (p+32) a.book 1 0

      k : SolanaM Unit) := by
  simp only [entries,writeMetasList,GovernRole.assoc,CreateInvoke.pureBind,
    UInt64.add_assoc,UInt64.reduceAdd]

theorem infoSeq (a : Views) (p : Ptr) (k : SolanaM Unit) :
    (writeInfosList p (views a) >>= fun _ => k) = (do
      CPI.writeAccountInfo p a.owner
      CPI.writeAccountInfo (p+56) a.ctrl
      CPI.writeAccountInfo (p+112) a.book

      k : SolanaM Unit) := by
  simp only [views,writeInfosList,GovernRole.assoc,CreateInvoke.pureBind,
    UInt64.add_assoc,UInt64.reduceAdd]

theorem fields (a : Views) (b g msg : Ptr) :
    tables a b g msg = (do
      let ms := b+40
      let is := b+88
      CPI.writeMeta ms a.owner 0 1
      CPI.writeMeta (ms+16) a.ctrl 0 1
      CPI.writeMeta (ms+32) a.book 1 0

      CPI.writeAccountInfo is a.owner
      CPI.writeAccountInfo (is+56) a.ctrl
      CPI.writeAccountInfo (is+112) a.book

      CPI.writeInstruction b (AccountView.keyPtr a.producer) ms 3 msg 485 : SolanaM Unit) := by
  change (do
    writeMetasList (b+40) (entries a)
    writeInfosList (b+88) (views a)
    CPI.writeInstruction b (AccountView.keyPtr a.producer) (b+40) 3 msg 485 : SolanaM Unit) = _
  rw [infoSeq,metaSeq]

theorem fit {b h : Ptr} (a : Views) (g : Ptr) (endPos : b.toNat+256 ≤ h.toNat)
    (high : h.toNat ≤ STACK_MEM_HI.toNat) : (layout a b g).Fits b h := by
  exact CpiBufLayout.Fits.of_metasFirst (entries := entries a) (views := views a)
    (groups := g) (count := 1) (Nat.le_refl b.toNat)
    (by simp only [entries,views,List.length_cons,List.length_nil];omega) high (by change 3 ≤ 255;decide) (by change 3 ≤ 255;decide)


theorem silent (a : Views) (b g msg : Ptr) : CashPacket.Quiet (tables a b g msg) := by
  change CashPacket.Quiet (do
    writeMetasList (b+40) (entries a)
    writeInfosList (b+88) (views a)
    CPI.writeInstruction b (AccountView.keyPtr a.producer) (b+40) 3 msg 485)
  apply CashPacket.chain (CashPacket.metas _ _)
  apply CashPacket.chain (CashPacket.infos _ _)
  intro s u h
  simp only [CPI.writeInstruction,Bind.bind,SolanaM.bind,storeU64,rawStoreU64] at h
  cases h;rfl


theorem split (a : Views) (seeds msg : Ptr) :
    LaneControl.invoke a.owner a.ctrl a.book a.producer seeds msg = (do
      let b ← stackAlloc 256
      tables a b (seeds+96) msg
      invoke b (seeds+96) : SolanaM Unit) := by
  simp only [fields,invoke,GovernRole.assoc]
  rfl

end Program.LaneControlTable
