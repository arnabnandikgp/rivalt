import CohortCloseView

namespace Program.CohortCloseFields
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

open AdlPermitFields (Data Width)

def marginFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.ma+10) (keyPtr q.d) 2003
  SolanaM.require ((← loadU8 (dataPtr q.ma) 8) == 7 && (← loadU8 (dataPtr q.ma) 79) == 2 && (← loadU8 (dataPtr q.ma) 78) == 0 && (← loadU8 (dataPtr q.ma) 82) == 0 &&
    (← loadU16 (dataPtr q.ma) 80) == 0) 6006

abbrev marginRel (b : Bundle) :=
  linked b.ma b.d 10 ∧ current b.ma ∧ byte b.ma.raw 79 = 2 ∧ byte b.ma.raw 78 = 0 ∧ byte b.ma.raw 82 = 0 ∧ Wire.read b.ma.raw.data 80 2 = 0

theorem marginTest (im : Data s q b) (w : Width b) (t : SvmState) :
    marginFields q s = .ok () t ↔ marginRel b ∧ t = s := by
  have := w.ma
  have lk10 : AccountImage.KeyAt s (dataPtr q.ma+10) (key b.ma.raw 10) :=
    AccountImage.asKey im.ma.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.ma+8) = byte b.ma.raw 8 :=
    AccountImage.asByte im.ma.bytes 8 (by omega)
  have v79 : s.mem (dataPtr q.ma+79) = byte b.ma.raw 79 :=
    AccountImage.asByte im.ma.bytes 79 (by omega)
  have v78 : s.mem (dataPtr q.ma+78) = byte b.ma.raw 78 :=
    AccountImage.asByte im.ma.bytes 78 (by omega)
  have v82 : s.mem (dataPtr q.ma+82) = byte b.ma.raw 82 :=
    AccountImage.asByte im.ma.bytes 82 (by omega)
  have half : s.readU16 (dataPtr q.ma+80) = 0 ↔ Wire.read b.ma.raw.data 80 2 = 0 := by
    rw [← UInt16.toNat_inj]
    exact (OwnerRead.read16 im.ma.bytes 80 (by omega)).symm ▸ Iff.rfl
  simp [marginFields,marginRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU16,rawLoadU16,half,
    AccountImage.keyEq lk10 im.d.key.bytes.data,v8,v79,v78,v82,and_assoc]
  <;> grind

def stateFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.st+10) (keyPtr q.m) 2003
  let status ← loadU8 (dataPtr q.st) 50
  SolanaM.require ((← loadU8 (dataPtr q.st) 8) == 7 && (status == 2 || status == 3)) 6007

theorem stateTest (im : Data s q b) (w : Width b) (t : SvmState) :
    stateFields q s = .ok () t ↔ AdlPermitFields.stateRel b ∧ t = s := by
  rw [← AdlPermitFields.stateTest im w t]
  simp only [stateFields,AdlPermitFields.stateFields,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff]

def isolatedFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.ip+10) (keyPtr q.ma) 2003
  SolanaM.require ((← loadU8 (dataPtr q.ip) 8) == 7 && (← loadU8 (dataPtr q.ip) 44) == 0 &&
    (← loadU32 (dataPtr q.ip) 53) == (← loadU32 (dataPtr q.m) 42)) 6005

theorem isolatedTest (im : Data s q b) (w : Width b) (t : SvmState) :
    isolatedFields q s = .ok () t ↔ AdlPermitFields.isolatedRel b ∧ t = s := by
  rw [← AdlPermitFields.isolatedTest im w t]
  simp only [isolatedFields,AdlPermitFields.isolatedFields,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff]

def layoutFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.l+10) (keyPtr q.d) 2003
  SolanaM.require ((← loadU8 (dataPtr q.l) 8) == 7 && (← loadU32 (dataPtr q.l) 42) == (← loadU32 (dataPtr q.m) 42)) 6021

theorem layoutTest (im : Data s q b) (w : Width b) (t : SvmState) :
    layoutFields q s = .ok () t ↔ AdlPermitFields.layoutRel b ∧ t = s := by
  rw [← AdlPermitFields.layoutTest im w t]
  simp only [layoutFields,AdlPermitFields.layoutFields,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff]

def executionFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.r+42) (keyPtr q.d) 2003
  requireKeyEq (dataPtr q.r+10) (keyPtr q.ip) 6023
  SolanaM.require ((← loadU8 (dataPtr q.r) 8) == 7) 6023

abbrev executionRel (b : Bundle) :=
  linked b.r b.d 42 ∧ linked b.r b.ip 10 ∧ current b.r

theorem executionTest (im : Data s q b) (w : Width b) (t : SvmState) :
    executionFields q s = .ok () t ↔ executionRel b ∧ t = s := by
  have := w.r
  have lk42 : AccountImage.KeyAt s (dataPtr q.r+42) (key b.r.raw 42) :=
    AccountImage.asKey im.r.bytes 42 (by omega)
  have lk10 : AccountImage.KeyAt s (dataPtr q.r+10) (key b.r.raw 10) :=
    AccountImage.asKey im.r.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.r+8) = byte b.r.raw 8 :=
    AccountImage.asByte im.r.bytes 8 (by omega)
  simp [executionFields,executionRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,
    AccountImage.keyEq lk42 im.d.key.bytes.data,AccountImage.keyEq lk10 im.ip.key.bytes.data,and_assoc]
  <;> grind

def snapshotFields (q : FlatDefaultWire.Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.risk+11) (keyPtr q.d) 2003
  requireKeyEq (dataPtr q.risk+43) (keyPtr q.m) 2003
  SolanaM.require ((← loadU8 (dataPtr q.risk) 8) == 7 && (← loadU32 (dataPtr q.risk) 75) == (← loadU32 (dataPtr q.m) 42)) 6004

theorem snapshotTest {q : FlatDefaultWire.Slots} {b : FlatDefaultRule.Bundle}
    (im : FlatDefaultData.Data s q msg b) (w : FlatDefaultData.Width b) (t : SvmState) :
    snapshotFields q s = .ok () t ↔ FlatDefaultFields.snapshotRel b ∧ t = s := by
  rw [← FlatDefaultFields.snapshotTest im w t]
  simp only [snapshotFields,FlatDefaultFields.snapshotFields,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff]

end Program.CohortCloseFields
