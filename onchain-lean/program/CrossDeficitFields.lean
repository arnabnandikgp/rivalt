import CrossDeficitSeeds

namespace Program.CrossDeficitFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open BankSlot (Slot)
open CollectSequence (bind)
open AdlPermitHeader (view)
open CrossDeficitWire (Slots)
variable {s t u : SvmState} {p len : Ptr} {q : Slots}
open JournalOpenSpace (Parent)
open GovernInput (Frame)
open CrossDeficitHeader (Images)

structure Data (s : SvmState) (q : Slots) (b : Bundle) : Prop where
  d : Parent s q.domain b.d
  ma : Parent s q.margin b.ma
  sess : Parent s q.session b.s
  low : ACC_MEM_LO.toNat ≤ (dataPtr q.margin).toNat
  top : (dataPtr q.margin).toNat + b.ma.raw.data.length < 2^64

theorem data (im : Images s q rt b)
    (top : (dataPtr q.margin).toNat + b.ma.raw.data.length < 2^64) : Data s q b :=
  ⟨⟨im.d.info.address,im.d.data,Nat.le_trans im.low im.d.high⟩,
   ⟨im.ma.info.address,im.ma.data,Nat.le_trans im.low im.ma.high⟩,
   ⟨im.sess.info.address,im.sess.data,Nat.le_trans im.low im.sess.high⟩,im.ma.high,top⟩

theorem Data.later {used : Nat} (im : Data s q b) (fr : Frame s t used) : Data t q b :=
  ⟨im.d.later fr,im.ma.later fr,im.sess.later fr,im.low,im.top⟩

structure Width (b : Bundle) : Prop where
  d : 82 ≤ b.d.raw.data.length
  ma : 162 ≤ b.ma.raw.data.length
  tail : 162 + 96*count b ≤ b.ma.raw.data.length
  sess : 103 ≤ b.s.raw.data.length

theorem width (h : header rt b) : Width b :=
  ⟨h.1.2.2.1,h.2.1.2.2.1,h.2.2.1,h.2.2.2.1.2.2.1⟩

def marginFields (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.margin+10) (keyPtr q.domain) 2001
  SolanaM.require ((← loadU8 (dataPtr q.margin) 8) == 7 && (← loadU8 (dataPtr q.margin) 78) == 1 &&
    (← loadU8 (dataPtr q.margin) 79) == 0 && (← loadU16 (dataPtr q.margin) 80) == 0 &&
    (← loadU8 (dataPtr q.margin) 82) == 0) 6006

abbrev marginRel (b : Bundle) :=
  linked b.ma b.d 10 ∧ current b.ma ∧ byte b.ma.raw 78 = 1 ∧ byte b.ma.raw 79 = 0 ∧
    Wire.read b.ma.raw.data 80 2 = 0 ∧ byte b.ma.raw 82 = 0

theorem marginTest (im : Data s q b) (w : Width b) (t : SvmState) :
    marginFields q s = .ok () t ↔ marginRel b ∧ t = s := by
  have := w.ma
  have lk10 : AccountImage.KeyAt s (dataPtr q.margin+10) (key b.ma.raw 10) :=
    AccountImage.asKey im.ma.bytes 10 (by omega)
  have v8 : s.mem (dataPtr q.margin+8) = byte b.ma.raw 8 :=
    AccountImage.asByte im.ma.bytes 8 (by omega)
  have v78 : s.mem (dataPtr q.margin+78) = byte b.ma.raw 78 :=
    AccountImage.asByte im.ma.bytes 78 (by omega)
  have v79 : s.mem (dataPtr q.margin+79) = byte b.ma.raw 79 :=
    AccountImage.asByte im.ma.bytes 79 (by omega)
  have v82 : s.mem (dataPtr q.margin+82) = byte b.ma.raw 82 :=
    AccountImage.asByte im.ma.bytes 82 (by omega)
  have half : s.readU16 (dataPtr q.margin+80) = 0 ↔ Wire.read b.ma.raw.data 80 2 = 0 := by
    rw [← UInt16.toNat_inj]
    exact (OwnerRead.read16 im.ma.bytes 80 (by omega)).symm ▸ Iff.rfl
  simp [marginFields,marginRel,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU16,rawLoadU16,half,
    AccountImage.keyEq lk10 im.d.key.bytes.data,v8,v78,v79,v82,and_assoc]
  <;> grind


def sessionFields (q : Slots) : SolanaM Unit := do
  let a := dataPtr q.session
  let p := dataPtr q.margin
  requireKeyEq (a+10) (keyPtr q.domain) 2001
  requireKeyEq (a+42) (keyPtr q.margin) 2001
  let id ← loadU64 a 74
  let n := (← loadU32 p 150).toUInt64
  let active ← inputAddr (p+154+n*96) 8
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 98) == 0 && id != 0 &&
    (← loadU64 active 0) == id) 6042

abbrev sessionRel (b : Bundle) :=
  linked b.s b.d 10 ∧ linked b.s b.ma 42 ∧ current b.s ∧ byte b.s.raw 98 = 0 ∧
    word b.s.raw 74 ≠ 0 ∧ word b.ma.raw (154+96*count b) = word b.s.raw 74

def pointer (s : SvmState) (p : Ptr) := p+154+(s.readU32 (p+150)).toUInt64*96

theorem active (im : Data s q b) (w : Width b) :
    let a := pointer s (dataPtr q.margin)
    inputAddr a 8 s = .ok a s ∧ s.readU64 (a+0) = word b.ma.raw (154+96*count b) := by
  let p := dataPtr q.margin
  have low : 0x400000000 ≤ p.toNat := im.low
  have fit : p.toNat+b.ma.raw.data.length < 2^64 := im.top
  have := w.tail
  have size : (s.readU32 (p+150)).toUInt64.toNat = count b := by
    rw [UInt32.toNat_toUInt64]
    exact read32 im.ma.bytes 150 (by omega)
  have loc : pointer s p = p+UInt64.ofNat (154+96*count b) := by
    rw [pointer,UInt64.ofNat_add,UInt64.ofNat_mul,← size,UInt64.ofNat_toNat,← UInt64.add_assoc,
      UInt64.mul_comm]
    rfl
  have addr := u64_add_ofNat_toNat_noWrap (a:=p) (k:=154+96*count b) (by omega)
  change inputAddr (pointer s p) 8 s = .ok (pointer s p) s ∧
    s.readU64 (pointer s p+0) = _
  rw [loc,UInt64.add_zero]
  refine ⟨inputAddr_ok (room:=8) (by omega) ?_ _,OwnerRead.wordAt im.ma.bytes _ (by omega)⟩
  change (p+UInt64.ofNat (154+96*count b)).toNat+8 < 2^64
  omega

end Program.CrossDeficitFields
