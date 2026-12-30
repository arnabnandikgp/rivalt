import IndividualRead

namespace Program.IndividualIdentity
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open IndividualRead (terms Codec)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open Governance (field asBytes)
variable {s t : SvmState} {p m account derived out : Ptr} {row : Raw}
  {margin address : Key} {bump : UInt8}

def seeds (margin : Key) (row : Raw) : List Bytes :=
  [[114,101,115,116,105,110,103],asBytes margin,field row 42 8]

def Identified (rt : StartRule.Runtime) (margin : Key) (row : Raw) :=
  Codec row ∧ key row 10 = margin ∧ byte row 8 = 7 ∧
    rt.find (seeds margin row) = some (row.account.key,byte row 9)

theorem load (rt : StartRule.Runtime)
    (im : BytesAt s p row.data) (len : row.data.length = 390)
    (ma : KeyAt s m margin) (name : KeyAt s account row.account.key)
    (find : rt.find (seeds margin row) = some (address,bump))
    (result : KeyAt s derived address) :
    Individual.load p m account derived bump s = .ok out t ↔
    Identified rt margin row ∧ out = atOffset p (terms row) ∧ t = s := by
  have link : readPubkey s (p+10) = readPubkey s m ↔ key row 10 = margin :=
    keyEq (asKey im 10 (by omega)) ma
  have ver : s.readU8 (p+8) = byte row 8 := asByte im 8 (by omega)
  have code : s.readU8 (p+9) = byte row 9 := asByte im 9 (by omega)
  have expected := keyEq name result
  simp only [Individual.load,bind_ok_iff,OwnerContext.one,IndividualRead.fields im len,
    requireKeyEq_ok_iff,loadU8_ok_iff,require_ok_iff,Bool.and_eq_true,beq_iff_eq,pure_ok_iff,
    Identified,find,Option.some.injEq,Prod.mk.injEq]
  constructor
  · rintro ⟨_,_,⟨fmt,rfl,rfl⟩,_,⟨matchKey,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨⟨v,b⟩,rfl⟩,_,⟨eq,rfl⟩,rfl,rfl⟩
    exact ⟨⟨fmt,link.mp matchKey,ver.symm.trans v,(expected.mp eq).symm,
      b.symm.trans code⟩,rfl,rfl⟩
  · rintro ⟨⟨fmt,k,v,eq,b⟩,rfl,rfl⟩
    exact ⟨_,_,⟨fmt,rfl,rfl⟩,_,⟨link.mpr k,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨⟨ver.trans v,code.trans b.symm⟩,rfl⟩,_,⟨expected.mpr eq.symm,rfl⟩,rfl,rfl⟩

end Program.IndividualIdentity
