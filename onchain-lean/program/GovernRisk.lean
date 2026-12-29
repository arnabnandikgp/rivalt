import GovernRenew

namespace Program.GovernRisk
variable {full : LeanSVM.Ptr}
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput GovernRoute GovernCheck
open OwnerPair (message program)

/-! Read the two copies of the market index as unsigned words.
The host compares all four bytes, including any leading zeroes. -/

def seeds (d m : Raw) : List Bytes :=
  [[114,105,115,107,95,115,110,97,112],field d 10 2,field m 42 4]

def Snapshot (e : Env) (d m a : Raw) : Prop :=
  GovernContract.Record e a (seeds d m) 243 [130,126,177,0,82,121,170,13] ∧
  key a 11 = d.account.key ∧ key a 43 = m.account.key ∧ field a 75 4 = field m 42 4 ∧
  byte a 242 ≤ 1 ∧ a.account.writable = true

theorem fields {s : SvmState} {p q : Ptr} {a m : Raw}
    (snap : BytesAt s p a.data) (market : BytesAt s q m.data)
    (asize : a.data.length = 243) (ms : m.data.length = 83) :
    s.readU32 (p+75) = s.readU32 (q+42) ↔ field a 75 4 = field m 42 4 := by
  have r : (s.readU32 (p+75)).toNat = Wire.read a.data 75 4 := read32 snap 75 (by omega)
  have j : (s.readU32 (q+42)).toNat = Wire.read m.data 42 4 := read32 market 42 (by omega)
  rw [← UInt32.toNat_inj,r,j]
  change decode (field a 75 4) = decode (field m 42 4) ↔ _
  have x := (Output.recover (field a 75 4)).2
  have y := (Output.recover (field m 42 4)).2
  rw [show (field a 75 4).length = 4 by simp [field,asize]] at x
  rw [show (field m 42 4).length = 4 by simp [field,ms]] at y
  exact ⟨fun h => x.symm.trans ((congrArg (encode 4) h).trans y),congrArg decode⟩

def inspect (d m a pid : Ptr) : SolanaM Unit := do
  Govern.record a pid 243 0x0daa795200b17e82
  requireWritable a
  let snap := AccountView.dataPtr a
  requireKeyEq (snap+11) (AccountView.keyPtr d)
  requireKeyEq (snap+43) (AccountView.keyPtr m)
  SolanaM.require ((← loadU32 snap 75) == (← loadU32 (AccountView.dataPtr m) 42)) 6004
  Owner.check ((← loadU8 snap 242) <= 1)

theorem parts (d m a pid : Ptr) :
    Govern.risk d m a pid =
      (inspect d m a pid >>= fun _ => GovernLookup.riskKey d m a pid) := by
  simp only [inspect,GovernRole.assoc]
  rfl

theorem inspected {s : SvmState} {dom market acc pid : Ptr} {e : Env} {d m a : Raw}
    (im : Image s acc a) (mi : Image s market m)
    (id : Address.Stored s pid e.runtime.clearing)
    (domainKey : Address.Stored s (AccountView.keyPtr dom) d.account.key)
    (asize : a.data.length = 243) (ms : m.data.length = 83) (t : SvmState) :
    inspect dom market acc pid s = .ok () t ↔
      (Header e a 243 0x0daa795200b17e82 ∧ a.account.writable = true ∧
       key a 11 = d.account.key ∧ key a 43 = m.account.key ∧ field a 75 4 = field m 42 4 ∧
       byte a 242 ≤ 1) ∧ t = s := by
  have header := fun t => GovernInput.record (e := e) (t := t) im id 243 0x0daa795200b17e82
    asize (by omega)
  have w : (¬s.mem (acc+ABI.accIsWritableOffset) = 0) ↔ a.account.writable = true := im.writable
  have x : readPubkey s (AccountView.dataPtr acc+11) = readPubkey s (AccountView.keyPtr dom) ↔
      key a 11 = d.account.key := GovernInput.linked im domainKey 11 (by omega)
  have y : readPubkey s (AccountView.dataPtr acc+43) = readPubkey s (AccountView.keyPtr market) ↔
      key a 43 = m.account.key := GovernInput.linked im mi.info.address 43 (by omega)
  have index := fields im.bytes mi.bytes asize ms
  have flag : s.mem (AccountView.dataPtr acc+242) = byte a 242 :=
    AccountImage.asByte im.bytes 242 (by omega)
  simp [inspect,bind_ok_iff,OwnerContext.one,header,requireWritable_ok_iff,requireKeyEq_ok_iff,
    w,x,y,Owner.check,loadU32,rawLoadU32,loadU8,rawLoadU8,require_ok_iff,index,flag,and_assoc]

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (full : Ptr)
    (e : Env) (g p d m st a : Raw) (ix : Bytes) : Prop where
  shared : GovernGate.Linked s i xs full e g p d m st ix
  length : ix.length = 18
  count : xs.length = 6
  tag : ix.take 8 = [82,251,31,123,11,149,198,159]
  account : Image s (accPtr i xs 5) a
  size : a.data.length = 243
  beforeRisk : (data i xs 4).toNat + 51 ≤ (data i xs 5).toNat
  beforeIx : (data i xs 5).toNat + 243 ≤ (message i xs).toNat
  risk : ∀ u, GovernGate.admitted s i xs full u → Derives e a (seeds d m)
    (GovernLookup.riskResult u (accPtr i xs 2) (accPtr i xs 3) (accPtr i xs 5) (program i xs full))
  room : 504 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  slot : s.slot.toNat = e.clock.slot

abbrev inspectRisk (i : Ptr) (xs : List SerializedAccSpec) (full : Ptr) : SolanaM Unit := do
  Govern.live (data i xs 4)
  Govern.risk (accPtr i xs 2) (accPtr i xs 3) (accPtr i xs 5) (program i xs full)

theorem live {s u : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d m st a ix) (ok : GovernGate.admitted s i xs full u) :
    Govern.live (data i xs 4) u =
      if byte st 50 = 2 then .ok () u else .err 6007 u := by
  have flag : u.mem (data i xs 4+50) = byte st 50 :=
    AccountImage.asByte (GovernGate.images link.shared ok).status 50 (by rw [link.shared.ss];decide)
  simp [Govern.live,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,flag,SolanaM.require]
  split <;> rfl

theorem checked {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st a : Raw} {ix : Bytes} {u : SvmState}
    (link : Linked s i xs full e g p d m st a ix) (ok : GovernGate.admitted s i xs full u) :
    Spec u (inspectRisk i xs full u) 112 (byte st 50 = 2 ∧ Snapshot e d m a) := by
  have f := (GovernGate.images link.shared ok).frame
  have im := after link.account f
  have h := inspected (e := e) (d := d) im (after link.shared.market f)
    (keyAfter link.shared.authority.id f) (keyAfter link.shared.authority.domainImage.info.address f)
    link.size link.shared.ms
  have room := link.room
  have := f.level
  have addr := GovernLookup.risk (domainRaw := d) (marketRaw := m) im (by omega) (link.risk _ ok)
  rw [inspectRisk,parts]
  apply GovernCheck.before
  · intro t
    rw [live link ok]
    by_cases yes : byte st 50 = 2 <;> simp [yes,eq_comm]
  apply GovernCheck.change (GovernCheck.before h addr)
  simp only [Snapshot,GovernContract.Record,Header,seeds]
  constructor
  · rintro ⟨⟨⟨pr,ex,sz,tag,ver⟩,w,x,y,j,b⟩,adr⟩
    exact ⟨⟨pr,ex,sz,tag,ver,adr⟩,x,y,j,b,w⟩
  · rintro ⟨⟨pr,ex,sz,tag,ver,adr⟩,x,y,j,b,w⟩
    exact ⟨⟨⟨pr,ex,sz,tag,ver⟩,w,x,y,j,b⟩,adr⟩

def Authorized (e : Env) (g p d m st a : Raw) :=
  GovernContract.Root e g p d ∧ GovernContract.Pair e d m st ∧ Snapshot e d m a

def admit (i : Ptr) (xs : List SerializedAccSpec) (full : Ptr) : SolanaM Unit := do
  root i xs full
  GovernRoute.terms i xs full
  inspectRisk i xs full

theorem decision {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d m st a ix) :
    Spec s (admit i xs full s) 360 (Authorized e g p d m st a ∧ byte st 50 = 2) := by
  refine GovernCheck.change (P := GovernContract.Root e g p d ∧ GovernContract.Pair e d m st ∧
    byte st 50 = 2 ∧ Snapshot e d m a) ?_
    ⟨fun ⟨r,pair,yes,snap⟩ => ⟨⟨r,pair,snap⟩,yes⟩,fun ⟨⟨r,pair,snap⟩,yes⟩ => ⟨r,pair,yes,snap⟩⟩
  apply combine (b := 200) (Q := GovernContract.Pair e d m st ∧ byte st 50 = 2 ∧ Snapshot e d m a) (f := root i xs full)
    (g := GovernRoute.terms i xs full >>= fun _ => inspectRisk i xs full)
    (GovernRoot.authority link.shared.authority)
  intro t ok _
  exact combine (b := 112) (f := GovernRoute.terms i xs full) (g := inspectRisk i xs full)
    (GovernGate.terms link.shared ok) (fun u pair _ => checked link ⟨t,ok,pair⟩)

theorem inactive {s u : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d m st a ix) (ok : GovernGate.admitted s i xs full u)
    (no : byte st 50 ≠ 2) : admit i xs full s = .err 6007 u := by
  have fail := live link ok
  rw [ite_eq_right no] at fail
  obtain ⟨t,auth,pair⟩ := ok
  simp only [admit,Bind.bind,SolanaM.bind,auth,pair,inspectRisk,fail]

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d m st a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d m st a ix) :
    Govern.entry i s =
      match admit i xs full s with
      | .err code t => .err code t
      | .ok _ t => Govern.revise (data i xs 3) (data i xs 4) (data i xs 5) (message i xs) t := by
  have len : ix.length = 18 := link.length
  have tag : s.readU64 (message i xs) = 0x9fc6950b7b1ffb52 :=
    (AccountImage.tagEq link.shared.input (by omega) _).mpr link.tag
  rw [revisionEntry link.shared.serialized (by have := link.shared.length;rw [UInt64.le_iff_toNat_le];change 18 ≤ full.toNat;omega) link.count tag]
  have ids : six i full xs = (admit i xs full >>= fun _ =>
      Govern.revise (data i xs 3) (data i xs 4) (data i xs 5) (message i xs)) := by
    simp only [admit,inspectRisk,GovernRole.assoc]
    rfl
  simp only [ids,Bind.bind,SolanaM.bind]
  cases admit i xs full s <;> rfl

end Program.GovernRisk
