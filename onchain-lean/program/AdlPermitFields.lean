import AdlPermitSeeds

namespace Program.AdlPermitFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open JournalOpenSpace (Parent)
open GovernInput (Frame keyAfter)

structure Data (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  g : Address.Stored s (keyPtr q.g) b.g.raw.account.key
  d : Parent s q.d b.d
  m : Parent s q.m b.m
  st : Parent s q.st b.st
  role : Parent s q.role b.role
  risk : Parent s q.risk b.risk
  e : Parent s q.e b.e
  ma : Parent s q.ma b.ma
  ip : Parent s q.ip b.ip
  l : Parent s q.l b.l
  r : Parent s q.r b.r

theorem Data.later {used : Nat} (im : Data s q b) (fr : Frame s t used) : Data t q b :=
  ⟨keyAfter im.g fr,im.d.later fr,im.m.later fr,im.st.later fr,im.role.later fr,
    im.risk.later fr,im.e.later fr,im.ma.later fr,im.ip.later fr,im.l.later fr,im.r.later fr⟩

structure Width (b : Bundle) : Prop where
  d : 82 ≤ b.d.raw.data.length
  m : 83 ≤ b.m.raw.data.length
  st : 51 ≤ b.st.raw.data.length
  role : 88 ≤ b.role.raw.data.length
  risk : 243 ≤ b.risk.raw.data.length
  e : 198 ≤ b.e.raw.data.length
  ma : 162 ≤ b.ma.raw.data.length
  ip : 157 ≤ b.ip.raw.data.length
  l : 64 ≤ b.l.raw.data.length
  r : 124 ≤ b.r.raw.data.length

theorem width (h : header rt b) : Width b :=
  ⟨h.1.2.2.1.2.2.1,h.1.2.2.2.1.2.2.1,h.1.2.2.2.2.1.2.2.1,h.1.2.2.2.2.2.1.2.2.1,
   h.1.2.2.2.2.2.2.1.2.2.1,h.2.1.1.2.2.1,h.2.1.2.1.2.2.1,h.2.1.2.2.2.1.2.2.1,
   h.2.1.2.2.2.2.1.2.2.1,h.2.1.2.2.2.2.2.2.2.1⟩

theorem markets {x y : Raw} {a m : Ptr} (i : Nat) (im : BytesAt s a x.data)
    (market : BytesAt s m y.data) (wide : i+4 ≤ x.data.length) (ml : 83 ≤ y.data.length) :
    s.readU32 (a+UInt64.ofNat i) = s.readU32 (m+42) ↔ field x i 4 = field y 42 4 := by
  have j : (s.readU32 (m+42)).toNat = Wire.read y.data 42 4 := read32 market 42 (by omega)
  rw [← UInt32.toNat_inj,read32 im i wide,j]
  change decode (field x i 4) = decode (field y 42 4) ↔ _
  have f := (Output.recover (field x i 4)).2
  have g := (Output.recover (field y 42 4)).2
  rw [show (field x i 4).length = 4 by simp [field];omega] at f
  rw [show (field y 42 4).length = 4 by simp [field];omega] at g
  exact ⟨fun h => f.symm.trans ((congrArg (encode 4) h).trans g),congrArg decode⟩

theorem bound (im : Data s q b) (w : Width b) :
    requireKeyEq (dataPtr q.e+62) (keyPtr q.ip) 6034 s = .ok () t ↔ linked b.e b.ip 62 ∧ t = s := by
  have := w.e
  have h : AccountImage.KeyAt s (dataPtr q.e+62) (key b.e.raw 62) :=
    AccountImage.asKey im.e.bytes 62 (by omega)
  rw [requireKeyEq_ok_iff,AccountImage.keyEq h im.ip.key.bytes.data]

def stateFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.st+10) (keyPtr q.m) 2001
  let status ← loadU8 (dataPtr q.st) 50
  SolanaM.require ((← loadU8 (dataPtr q.st) 8) == 7 && (status == 2 || status == 3)) 6007

abbrev stateRel (b : Bundle) :=
  linked b.st b.m 10 ∧ current b.st ∧ (byte b.st.raw 50 = 2 ∨ byte b.st.raw 50 = 3)

theorem stateTest (im : Data s q b) (w : Width b) (t : SvmState) :
    stateFields q s = .ok () t ↔ stateRel b ∧ t = s := by
  have := w.st
  have lk10 : AccountImage.KeyAt s (dataPtr q.st+10) (key b.st.raw 10) :=
    AccountImage.asKey im.st.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.st+8) = byte b.st.raw 8 :=
    AccountImage.asByte im.st.bytes 8 (by omega)
  have v50 : s.mem (dataPtr q.st+50) = byte b.st.raw 50 :=
    AccountImage.asByte im.st.bytes 50 (by omega)
  simp [stateFields,stateRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,
    AccountImage.keyEq lk10 im.m.key.bytes.data,v8,v50,and_assoc]
  <;> grind

def guardianFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.role+10) (keyPtr q.d) 2001
  requireKeyEq (dataPtr q.role+42) (keyPtr q.g) 6001
  SolanaM.require ((← loadU8 (dataPtr q.role) 8) == 7 && (← loadU8 (dataPtr q.role) 78) == 2 &&
    (← loadU32 (dataPtr q.role) 74) == (← loadU32 (dataPtr q.m) 42) && (← loadU8 (dataPtr q.role) 87) == 1) 6001

abbrev guardianRel (b : Bundle) :=
  linked b.role b.d 10 ∧ linked b.role b.g 42 ∧ current b.role ∧ byte b.role.raw 78 = 2 ∧ field b.role.raw 74 4 = mid b ∧ byte b.role.raw 87 = 1

theorem guardianTest (im : Data s q b) (w : Width b) (t : SvmState) :
    guardianFields q s = .ok () t ↔ guardianRel b ∧ t = s := by
  have := w.role
  have lk10 : AccountImage.KeyAt s (dataPtr q.role+10) (key b.role.raw 10) :=
    AccountImage.asKey im.role.bytes 10 (by omega)
  have lk42 : AccountImage.KeyAt s (dataPtr q.role+42) (key b.role.raw 42) :=
    AccountImage.asKey im.role.bytes 42 (by omega)
  have v8 : s.mem (dataPtr q.role+8) = byte b.role.raw 8 :=
    AccountImage.asByte im.role.bytes 8 (by omega)
  have v78 : s.mem (dataPtr q.role+78) = byte b.role.raw 78 :=
    AccountImage.asByte im.role.bytes 78 (by omega)
  have v87 : s.mem (dataPtr q.role+87) = byte b.role.raw 87 :=
    AccountImage.asByte im.role.bytes 87 (by omega)
  have idEq : s.readU32 (dataPtr q.role+74) = s.readU32 (dataPtr q.m+42) ↔
      field b.role.raw 74 4 = mid b := markets (x:=b.role.raw) (y:=b.m.raw) 74
    im.role.bytes im.m.bytes (by omega) w.m
  simp [guardianFields,guardianRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,
    AccountImage.keyEq lk10 im.d.key.bytes.data,AccountImage.keyEq lk42 im.g.bytes.data,v8,v78,v87,and_assoc]
  <;> grind

def snapshotFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.risk+11) (keyPtr q.d) 2001
  requireKeyEq (dataPtr q.risk+43) (keyPtr q.m) 2001
  SolanaM.require ((← loadU8 (dataPtr q.risk) 8) == 7 && (← loadU32 (dataPtr q.risk) 75) == (← loadU32 (dataPtr q.m) 42) &&
    (← loadU8 (dataPtr q.risk) 213) == 1) 6020

abbrev snapshotRel (b : Bundle) :=
  linked b.risk b.d 11 ∧ linked b.risk b.m 43 ∧ current b.risk ∧ field b.risk.raw 75 4 = mid b ∧ byte b.risk.raw 213 = 1

theorem snapshotTest (im : Data s q b) (w : Width b) (t : SvmState) :
    snapshotFields q s = .ok () t ↔ snapshotRel b ∧ t = s := by
  have := w.risk
  have lk11 : AccountImage.KeyAt s (dataPtr q.risk+11) (key b.risk.raw 11) :=
    AccountImage.asKey im.risk.bytes 11 (by omega)
  have lk43 : AccountImage.KeyAt s (dataPtr q.risk+43) (key b.risk.raw 43) :=
    AccountImage.asKey im.risk.bytes 43 (by omega)
  have v8 : s.mem (dataPtr q.risk+8) = byte b.risk.raw 8 :=
    AccountImage.asByte im.risk.bytes 8 (by omega)
  have v213 : s.mem (dataPtr q.risk+213) = byte b.risk.raw 213 :=
    AccountImage.asByte im.risk.bytes 213 (by omega)
  have idEq : s.readU32 (dataPtr q.risk+75) = s.readU32 (dataPtr q.m+42) ↔
      field b.risk.raw 75 4 = mid b := markets (x:=b.risk.raw) (y:=b.m.raw) 75
    im.risk.bytes im.m.bytes (by omega) w.m
  simp [snapshotFields,snapshotRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,
    AccountImage.keyEq lk11 im.d.key.bytes.data,AccountImage.keyEq lk43 im.m.key.bytes.data,v8,v213,and_assoc]
  <;> grind

def evidenceFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.e+10) (keyPtr q.d) 2001
  SolanaM.require ((← loadU8 (dataPtr q.e) 8) == 7 && (← loadU32 (dataPtr q.e) 42) == (← loadU32 (dataPtr q.m) 42) &&
    (← loadU64 (dataPtr q.e) 46) == (← loadU64 (dataPtr q.risk) 222) &&
    (← loadU64 (dataPtr q.e) 54) == (← loadU64 (dataPtr q.risk) 214)) 6034

abbrev evidenceRel (b : Bundle) :=
  linked b.e b.d 10 ∧ current b.e ∧ field b.e.raw 42 4 = mid b ∧
  word b.e.raw 46 = word b.risk.raw 222 ∧ word b.e.raw 54 = word b.risk.raw 214

theorem evidenceTest (im : Data s q b) (w : Width b) (t : SvmState) :
    evidenceFields q s = .ok () t ↔ evidenceRel b ∧ t = s := by
  have := w.e
  have lk10 : AccountImage.KeyAt s (dataPtr q.e+10) (key b.e.raw 10) :=
    AccountImage.asKey im.e.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.e+8) = byte b.e.raw 8 :=
    AccountImage.asByte im.e.bytes 8 (by omega)
  have idEq : s.readU32 (dataPtr q.e+42) = s.readU32 (dataPtr q.m+42) ↔
      field b.e.raw 42 4 = mid b := markets (x:=b.e.raw) (y:=b.m.raw) 42
    im.e.bytes im.m.bytes (by omega) w.m
  have := w.risk
  have v46 : s.readU64 (dataPtr q.e+46) = word b.e.raw 46 :=
    OwnerRead.wordAt im.e.bytes 46 (by omega)
  have r222 : s.readU64 (dataPtr q.risk+222) = word b.risk.raw 222 :=
    OwnerRead.wordAt im.risk.bytes 222 (by omega)
  have v54 : s.readU64 (dataPtr q.e+54) = word b.e.raw 54 :=
    OwnerRead.wordAt im.e.bytes 54 (by omega)
  have r214 : s.readU64 (dataPtr q.risk+214) = word b.risk.raw 214 :=
    OwnerRead.wordAt im.risk.bytes 214 (by omega)
  simp [evidenceFields,evidenceRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,loadU64,rawLoadU64,v46,r222,v54,r214,
    AccountImage.keyEq lk10 im.d.key.bytes.data,v8,and_assoc]
  <;> grind

def marginFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.ma+10) (keyPtr q.d) 2001
  SolanaM.require ((← loadU8 (dataPtr q.ma) 8) == 7 && (← loadU8 (dataPtr q.ma) 78) == 0 && (← loadU8 (dataPtr q.ma) 82) == 0 &&
    (← loadU16 (dataPtr q.ma) 80) == 0) 6006

abbrev marginRel (b : Bundle) :=
  linked b.ma b.d 10 ∧ current b.ma ∧ byte b.ma.raw 78 = 0 ∧ byte b.ma.raw 82 = 0 ∧ Wire.read b.ma.raw.data 80 2 = 0

theorem marginTest (im : Data s q b) (w : Width b) (t : SvmState) :
    marginFields q s = .ok () t ↔ marginRel b ∧ t = s := by
  have := w.ma
  have lk10 : AccountImage.KeyAt s (dataPtr q.ma+10) (key b.ma.raw 10) :=
    AccountImage.asKey im.ma.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.ma+8) = byte b.ma.raw 8 :=
    AccountImage.asByte im.ma.bytes 8 (by omega)
  have v78 : s.mem (dataPtr q.ma+78) = byte b.ma.raw 78 :=
    AccountImage.asByte im.ma.bytes 78 (by omega)
  have v82 : s.mem (dataPtr q.ma+82) = byte b.ma.raw 82 :=
    AccountImage.asByte im.ma.bytes 82 (by omega)
  have half : s.readU16 (dataPtr q.ma+80) = 0 ↔ Wire.read b.ma.raw.data 80 2 = 0 := by
    rw [← UInt16.toNat_inj]
    exact (OwnerRead.read16 im.ma.bytes 80 (by omega)).symm ▸ Iff.rfl
  simp [marginFields,marginRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU16,rawLoadU16,half,
    AccountImage.keyEq lk10 im.d.key.bytes.data,v8,v78,v82,and_assoc]
  <;> grind

def isolatedFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.ip+10) (keyPtr q.ma) 2001
  SolanaM.require ((← loadU8 (dataPtr q.ip) 8) == 7 && (← loadU8 (dataPtr q.ip) 44) == 0 &&
    (← loadU32 (dataPtr q.ip) 53) == (← loadU32 (dataPtr q.m) 42)) 6005

abbrev isolatedRel (b : Bundle) :=
  linked b.ip b.ma 10 ∧ current b.ip ∧ byte b.ip.raw 44 = 0 ∧ field b.ip.raw 53 4 = mid b

theorem isolatedTest (im : Data s q b) (w : Width b) (t : SvmState) :
    isolatedFields q s = .ok () t ↔ isolatedRel b ∧ t = s := by
  have := w.ip
  have lk10 : AccountImage.KeyAt s (dataPtr q.ip+10) (key b.ip.raw 10) :=
    AccountImage.asKey im.ip.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.ip+8) = byte b.ip.raw 8 :=
    AccountImage.asByte im.ip.bytes 8 (by omega)
  have v44 : s.mem (dataPtr q.ip+44) = byte b.ip.raw 44 :=
    AccountImage.asByte im.ip.bytes 44 (by omega)
  have idEq : s.readU32 (dataPtr q.ip+53) = s.readU32 (dataPtr q.m+42) ↔
      field b.ip.raw 53 4 = mid b := markets (x:=b.ip.raw) (y:=b.m.raw) 53
    im.ip.bytes im.m.bytes (by omega) w.m
  simp [isolatedFields,isolatedRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,
    AccountImage.keyEq lk10 im.ma.key.bytes.data,v8,v44,and_assoc]
  <;> grind

def layoutFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.l+10) (keyPtr q.d) 2001
  SolanaM.require ((← loadU8 (dataPtr q.l) 8) == 7 && (← loadU32 (dataPtr q.l) 42) == (← loadU32 (dataPtr q.m) 42)) 6021

abbrev layoutRel (b : Bundle) :=
  linked b.l b.d 10 ∧ current b.l ∧ field b.l.raw 42 4 = mid b

theorem layoutTest (im : Data s q b) (w : Width b) (t : SvmState) :
    layoutFields q s = .ok () t ↔ layoutRel b ∧ t = s := by
  have := w.l
  have lk10 : AccountImage.KeyAt s (dataPtr q.l+10) (key b.l.raw 10) :=
    AccountImage.asKey im.l.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.l+8) = byte b.l.raw 8 :=
    AccountImage.asByte im.l.bytes 8 (by omega)
  have idEq : s.readU32 (dataPtr q.l+42) = s.readU32 (dataPtr q.m+42) ↔
      field b.l.raw 42 4 = mid b := markets (x:=b.l.raw) (y:=b.m.raw) 42
    im.l.bytes im.m.bytes (by omega) w.m
  simp [layoutFields,layoutRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,
    AccountImage.keyEq lk10 im.d.key.bytes.data,v8,and_assoc]
  <;> grind

def executionFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.r+42) (keyPtr q.d) 2001
  requireKeyEq (dataPtr q.r+10) (keyPtr q.ip) 6023
  SolanaM.require ((← loadU8 (dataPtr q.r) 8) == 7 && (← loadU8 (dataPtr q.r) 74) == 0 &&
    (← loadU32 (dataPtr q.r) 75) == (← loadU32 (dataPtr q.m) 42)) 6023

abbrev executionRel (b : Bundle) :=
  linked b.r b.d 42 ∧ linked b.r b.ip 10 ∧ current b.r ∧ byte b.r.raw 74 = 0 ∧ field b.r.raw 75 4 = mid b

theorem executionTest (im : Data s q b) (w : Width b) (t : SvmState) :
    executionFields q s = .ok () t ↔ executionRel b ∧ t = s := by
  have := w.r
  have lk42 : AccountImage.KeyAt s (dataPtr q.r+42) (key b.r.raw 42) :=
    AccountImage.asKey im.r.bytes 42 (by omega)
  have lk10 : AccountImage.KeyAt s (dataPtr q.r+10) (key b.r.raw 10) :=
    AccountImage.asKey im.r.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.r+8) = byte b.r.raw 8 :=
    AccountImage.asByte im.r.bytes 8 (by omega)
  have v74 : s.mem (dataPtr q.r+74) = byte b.r.raw 74 :=
    AccountImage.asByte im.r.bytes 74 (by omega)
  have idEq : s.readU32 (dataPtr q.r+75) = s.readU32 (dataPtr q.m+42) ↔
      field b.r.raw 75 4 = mid b := markets (x:=b.r.raw) (y:=b.m.raw) 75
    im.r.bytes im.m.bytes (by omega) w.m
  simp [executionFields,executionRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,
    AccountImage.keyEq lk42 im.d.key.bytes.data,AccountImage.keyEq lk10 im.ip.key.bytes.data,v8,v74,and_assoc]
  <;> grind

end Program.AdlPermitFields
