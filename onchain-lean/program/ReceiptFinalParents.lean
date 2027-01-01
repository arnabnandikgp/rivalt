import ReceiptFinalData
import FlatDefaultSeeds

namespace Program.ReceiptFinalParents
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule (Bundle)
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open Governance (field)
open AdlPermitRule (linked current)
open ReceiptFinalData (Data Width)
open FlatDefaultSeeds
open GovernCheck (Spec combine asSpec)

def settlementFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.pool+10) (keyPtr q.d) 2001
  SolanaM.require ((← loadU8 (dataPtr q.pool) 8) == 7 &&
    (← loadU32 (dataPtr q.pool) 42) == (← loadU32 (dataPtr q.m) 42) &&
    (← loadU16 (dataPtr q.pool) 46) == 0) 6004

abbrev settlementRel (b : Bundle) :=
  linked b.pool b.d 10 ∧ current b.pool ∧ field b.pool.raw 42 4 = FlatDefaultRule.mid b.cash ∧ Wire.read b.pool.raw.data 46 2 = 0

theorem settlementTest (im : Data s q msg b) (w : Width b) (t : SvmState) :
    settlementFields q s = .ok () t ↔ settlementRel b ∧ t = s := by
  have := w.pool
  have lk10 : AccountImage.KeyAt s (dataPtr q.pool+10) (key b.pool.raw 10) :=
    AccountImage.asKey im.pool.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.pool+8) = byte b.pool.raw 8 :=
    AccountImage.asByte im.pool.bytes 8 (by omega)
  have idEq : s.readU32 (dataPtr q.pool+42) = s.readU32 (dataPtr q.m+42) ↔
      field b.pool.raw 42 4 = FlatDefaultRule.mid b.cash := AdlPermitFields.markets (x:=b.pool.raw) (y:=b.m.raw) 42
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

abbrev settlementCheck (q : Slots) := FlatDefaultAccounts.settlement q.d q.m q.pool q.pid

theorem settlementSpec (im : Data s q msg b) (w : Width b) (room : 104 ≤ s.stackSp.toNat) :
    Spec s (settlementCheck q s) 104 (settlementLookup s q.cash = some b.pool.raw.account.key ∧ settlementRel b) := by
  have parts : settlementCheck q = (settlementKey q.cash >>= fun _ => settlementFields q) := by
    simp only [settlementCheck,FlatDefaultAccounts.settlement,AdlPermitAccounts.derive,settlementKey,ReceiptFinalWire.Slots.cash,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (settlementAddress (q:=q.cash) im.pool.key room) fun _ _ fr =>
    asSpec (settlementTest (im.later fr) w)

abbrev journalCheck (q : Slots) := FlatDefaultAccounts.journal q.d q.m q.i q.j q.pid

theorem journalSpec (im : Data s q msg b) (w : Width b) (room : 128 ≤ s.stackSp.toNat) :
    Spec s (journalCheck q s) 128 (journalLookup s q.cash = some b.j.raw.account.key ∧ journalRel b) := by
  have parts : journalCheck q = (journalKey q.cash >>= fun _ => journalFields q) := by
    simp only [journalCheck,FlatDefaultAccounts.journal,AdlPermitAccounts.derive,journalKey,ReceiptFinalWire.Slots.cash,MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (journalAddress (q:=q.cash) im.j.key room) fun _ _ fr =>
    asSpec (journalTest (im.later fr) w)

end Program.ReceiptFinalParents
