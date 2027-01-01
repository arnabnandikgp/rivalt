import CancelLookup
import IndividualIdentity

namespace Program.CancelLookupLink
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec row : Raw} {k : Key} {bump : UInt8}

variable {margin : Key} {derived : Ptr}

def Linked (row rec market : Raw) : Prop :=
  key row 50 = key rec 10 ∧ Wire.read row.data 148 4 = Wire.read market.data 42 4

theorem checked (im : BytesAt s p row.data) (size : row.data.length = 390)
    (exec : BytesAt s r rec.data) (rl : rec.data.length = 124)
    (listing : BytesAt s m market.data) (ml : market.data.length = 83) :
    CancelLookup.link p r m s = .ok () t ↔ Linked row rec market ∧ t = s := by
  have financial : readPubkey s (p+50) = readPubkey s (r+10) ↔ key row 50 = key rec 10 :=
    keyEq (asKey im 50 (by omega)) (asKey exec 10 (by omega))
  have listed : s.readU32 (p+148) = s.readU32 (m+42) ↔
      Wire.read row.data 148 4 = Wire.read market.data 42 4 := by
    rw [← UInt32.toNat_inj,← read32 im 148 (by omega),← read32 listing 42 (by omega)]
    rfl
  simp only [CancelLookup.link,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,loadU32_ok_iff,
    require_ok_iff,beq_iff_eq,financial,Linked]
  constructor
  · rintro ⟨_,⟨matchKey,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,eq,rfl⟩
    exact ⟨⟨matchKey,listed.mp eq⟩,rfl⟩
  · rintro ⟨⟨matchKey,eq⟩,rfl⟩
    exact ⟨_,⟨matchKey,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,listed.mpr eq,rfl⟩

def Identity (margin : Key) (row : Raw) (k : Key) (bump : UInt8) :=
  key row 10 = margin ∧ byte row 8 = 7 ∧ k = row.account.key ∧ bump = byte row 9

theorem identity (im : BytesAt s p row.data) (size : row.data.length = 390)
    (ma : KeyAt s m margin) (name : KeyAt s a row.account.key) (found : KeyAt s derived k) :
    CancelLookup.identity p m a derived bump s = .ok () t ↔ Identity margin row k bump ∧ t = s := by
  have link : readPubkey s (p+10) = readPubkey s m ↔ key row 10 = margin :=
    keyEq (asKey im 10 (by omega)) ma
  have ver : s.readU8 (p+8) = byte row 8 := asByte im 8 (by omega)
  have code : s.readU8 (p+9) = byte row 9 := asByte im 9 (by omega)
  have expected := keyEq name found
  simp only [CancelLookup.identity,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    loadU8_ok_iff,require_ok_iff,Bool.and_eq_true,beq_iff_eq,Identity]
  constructor
  · rintro ⟨_,⟨matchKey,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨⟨v,b⟩,rfl⟩,eq,rfl⟩
    exact ⟨⟨link.mp matchKey,ver.symm.trans v,(expected.mp eq).symm,b.symm.trans code⟩,rfl⟩
  · rintro ⟨⟨matchKey,v,eq,b⟩,rfl⟩
    exact ⟨_,⟨link.mpr matchKey,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨⟨ver.trans v,code.trans b.symm⟩,rfl⟩,expected.mpr eq.symm,rfl⟩

end Program.CancelLookupLink
