import FlatDefaultData

namespace Program.FlatDefaultFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open Governance (field)
open AdlPermitRule (linked current)
open FlatDefaultData (Data Width)

def stateFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.st+10) (keyPtr q.m) 2001
  let status ← loadU8 (dataPtr q.st) 50
  SolanaM.require ((← loadU8 (dataPtr q.st) 8) == 7 && status >= 2) 6007

abbrev stateRel (b : Bundle) :=
  linked b.st b.m 10 ∧ current b.st ∧ 2 ≤ byte b.st.raw 50

theorem stateTest (im : Data s q msg b) (w : Width b) (t : SvmState) :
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

def snapshotFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.risk+11) (keyPtr q.d) 2001
  requireKeyEq (dataPtr q.risk+43) (keyPtr q.m) 2001
  SolanaM.require ((← loadU8 (dataPtr q.risk) 8) == 7 && (← loadU32 (dataPtr q.risk) 75) == (← loadU32 (dataPtr q.m) 42)) 6004

abbrev snapshotRel (b : Bundle) :=
  linked b.risk b.d 11 ∧ linked b.risk b.m 43 ∧ current b.risk ∧ field b.risk.raw 75 4 = mid b

theorem snapshotTest (im : Data s q msg b) (w : Width b) (t : SvmState) :
    snapshotFields q s = .ok () t ↔ snapshotRel b ∧ t = s := by
  have := w.risk
  have lk11 : AccountImage.KeyAt s (dataPtr q.risk+11) (key b.risk.raw 11) :=
    AccountImage.asKey im.risk.bytes 11 (by omega)
  have lk43 : AccountImage.KeyAt s (dataPtr q.risk+43) (key b.risk.raw 43) :=
    AccountImage.asKey im.risk.bytes 43 (by omega)
  have v8 : s.mem (dataPtr q.risk+8) = byte b.risk.raw 8 :=
    AccountImage.asByte im.risk.bytes 8 (by omega)
  have idEq : s.readU32 (dataPtr q.risk+75) = s.readU32 (dataPtr q.m+42) ↔
      field b.risk.raw 75 4 = mid b := AdlPermitFields.markets (x:=b.risk.raw) (y:=b.m.raw) 75
    im.risk.bytes im.m.bytes (by omega) w.m
  simp [snapshotFields,snapshotRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,
    AccountImage.keyEq lk11 im.d.key.bytes.data,AccountImage.keyEq lk43 im.m.key.bytes.data,v8,and_assoc]
  <;> grind

def settlementFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.pool+10) (keyPtr q.d) 2001
  SolanaM.require ((← loadU8 (dataPtr q.pool) 8) == 7 &&
    (← loadU32 (dataPtr q.pool) 42) == (← loadU32 (dataPtr q.m) 42) &&
    (← loadU16 (dataPtr q.pool) 46) == 0) 6004

abbrev settlementRel (b : Bundle) :=
  linked b.pool b.d 10 ∧ current b.pool ∧ field b.pool.raw 42 4 = mid b ∧ Wire.read b.pool.raw.data 46 2 = 0

theorem settlementTest (im : Data s q msg b) (w : Width b) (t : SvmState) :
    settlementFields q s = .ok () t ↔ settlementRel b ∧ t = s := by
  have := w.pool
  have lk10 : AccountImage.KeyAt s (dataPtr q.pool+10) (key b.pool.raw 10) :=
    AccountImage.asKey im.pool.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.pool+8) = byte b.pool.raw 8 :=
    AccountImage.asByte im.pool.bytes 8 (by omega)
  have idEq : s.readU32 (dataPtr q.pool+42) = s.readU32 (dataPtr q.m+42) ↔
      field b.pool.raw 42 4 = mid b := AdlPermitFields.markets (x:=b.pool.raw) (y:=b.m.raw) 42
    im.pool.bytes im.m.bytes (by omega) w.m
  have half : s.readU16 (dataPtr q.pool+46) = 0 ↔ Wire.read b.pool.raw.data 46 2 = 0 := by
    rw [← UInt16.toNat_inj]
    exact (OwnerRead.read16 im.pool.bytes 46 (by omega)).symm ▸ Iff.rfl
  simp [settlementFields,settlementRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,loadU16,rawLoadU16,
    AccountImage.keyEq lk10 im.d.key.bytes.data,v8,half,idEq,and_assoc]
  <;> grind

def journalFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.j+10) (keyPtr q.d) 2001
  requireKeyEq (dataPtr q.j+42) (keyPtr q.m) 2001
  requireKeyEq (dataPtr q.j+74) (keyPtr q.i) 2001
  SolanaM.require ((← loadU8 (dataPtr q.j) 8) == 7 &&
    (← loadU16 (dataPtr q.j) 106) == 0) 6004

abbrev journalRel (b : Bundle) :=
  linked b.j b.d 10 ∧ linked b.j b.m 42 ∧ linked b.j b.i 74 ∧ current b.j ∧ Wire.read b.j.raw.data 106 2 = 0

theorem journalTest (im : Data s q msg b) (w : Width b) (t : SvmState) :
    journalFields q s = .ok () t ↔ journalRel b ∧ t = s := by
  have := w.j
  have lk10 : AccountImage.KeyAt s (dataPtr q.j+10) (key b.j.raw 10) :=
    AccountImage.asKey im.j.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.j+8) = byte b.j.raw 8 :=
    AccountImage.asByte im.j.bytes 8 (by omega)
  have lk42 : AccountImage.KeyAt s (dataPtr q.j+42) (key b.j.raw 42) :=
    AccountImage.asKey im.j.bytes 42 (by omega)
  have lk74 : AccountImage.KeyAt s (dataPtr q.j+74) (key b.j.raw 74) :=
    AccountImage.asKey im.j.bytes 74 (by omega)
  have half : s.readU16 (dataPtr q.j+106) = 0 ↔ Wire.read b.j.raw.data 106 2 = 0 := by
    rw [← UInt16.toNat_inj]
    exact (OwnerRead.read16 im.j.bytes 106 (by omega)).symm ▸ Iff.rfl
  simp [journalFields,journalRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU16,rawLoadU16,
    AccountImage.keyEq lk10 im.d.key.bytes.data,v8,half,
    AccountImage.keyEq lk42 im.m.key.bytes.data,AccountImage.keyEq lk74 im.i.key.bytes.data,and_assoc]
  <;> grind

def evidenceFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.e+10) (keyPtr q.d) 2001
  let revision ← loadU64 (dataPtr q.risk) 214
  let original ← loadU64 (dataPtr q.e) 54
  let status ← loadU8 (dataPtr q.risk) 213
  SolanaM.require ((← loadU8 (dataPtr q.e) 8) == 7 &&
    (← loadU32 (dataPtr q.e) 42) == (← loadU32 (dataPtr q.m) 42) &&
    (← loadU64 (dataPtr q.e) 46) == (← loadU64 q.ix 8) &&
    ((status == 1 && original == revision) ||
      (status == 2 && original != 0xffffffffffffffff && original+1 == revision))) 6034

abbrev evidenceRel (msg : Bytes) (b : Bundle) :=
  linked b.e b.d 10 ∧ current b.e ∧ field b.e.raw 42 4 = mid b ∧
  (word b.e.raw 46).toNat = Wire.read msg 8 8 ∧ revision b

theorem successor (x y : UInt64) :
    x ≠ 0xffffffffffffffff ∧ x + 1 = y ↔ x.toNat+1 = y.toNat := by
  have := x.toNat_lt
  have := y.toNat_lt
  rw [Ne,← UInt64.toNat_inj,← UInt64.toNat_inj (a:=x+1),UInt64.toNat_add]
  change x.toNat ≠ 18446744073709551615 ∧ (x.toNat+1)%18446744073709551616 = y.toNat ↔ _
  omega

theorem evidenceTest (sel : selected msg) (im : Data s q msg b) (w : Width b) (t : SvmState) :
    evidenceFields q s = .ok () t ↔ evidenceRel msg b ∧ t = s := by
  have := w.e
  have lk10 : AccountImage.KeyAt s (dataPtr q.e+10) (key b.e.raw 10) :=
    AccountImage.asKey im.e.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.e+8) = byte b.e.raw 8 :=
    AccountImage.asByte im.e.bytes 8 (by omega)
  have idEq : s.readU32 (dataPtr q.e+42) = s.readU32 (dataPtr q.m+42) ↔
      field b.e.raw 42 4 = mid b := AdlPermitFields.markets (x:=b.e.raw) (y:=b.m.raw) 42
    im.e.bytes im.m.bytes (by omega) w.m
  have := w.risk
  have v46 : s.readU64 (dataPtr q.e+46) = word b.e.raw 46 :=
    OwnerRead.wordAt im.e.bytes 46 (by omega)
  have msgLen := sel.1
  have instruction : s.readU64 (dataPtr q.e+46) = s.readU64 (q.ix+8) ↔
      (word b.e.raw 46).toNat = Wire.read msg 8 8 := by
    rw [v46,← UInt64.toNat_inj]
    exact (OwnerImage.read64 im.ix 8 (by omega)).symm ▸ Iff.rfl
  have v213 : s.mem (dataPtr q.risk+213) = byte b.risk.raw 213 :=
    AccountImage.asByte im.risk.bytes 213 (by omega)
  have v54 : s.readU64 (dataPtr q.e+54) = word b.e.raw 54 :=
    OwnerRead.wordAt im.e.bytes 54 (by omega)
  have r214 : s.readU64 (dataPtr q.risk+214) = word b.risk.raw 214 :=
    OwnerRead.wordAt im.risk.bytes 214 (by omega)
  have next : word b.e.raw 54 ≠ 0xffffffffffffffff ∧ word b.e.raw 54 + 1 = word b.risk.raw 214 ↔
      (word b.e.raw 54).toNat+1 = (word b.risk.raw 214).toNat := successor _ _
  simp [evidenceFields,evidenceRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,loadU64,rawLoadU64,
    instruction,v213,v54,r214,revision,next,AccountImage.keyEq lk10 im.d.key.bytes.data,v8,and_assoc]
  <;> grind

end Program.FlatDefaultFields
