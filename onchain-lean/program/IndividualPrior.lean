import RestingBalance

namespace Program.IndividualPrior
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open IndividualRead (terms Codec)
open CollectSequence (bind)
open AccountImage (asKey keyEq)
variable {s t : SvmState} {p r b expected gen reserved out : Ptr} {row rec listing : Raw}

def Prepared (row : Raw) := byte row (terms row+56) = 0

def Matches (row rec listing : Raw) (expected : Ptr) :=
  word row (terms row+8) = expected ∧ (Prepared row ∨
    key row 50 = key rec 10 ∧ Wire.read row.data 148 4 = Wire.read listing.data 42 4)

def Prior (row : Raw) (expected gen reserved : Ptr) (left : Nat) :=
  (Prepared row ∧ left = reserved.toNat) ∨
  (RestingBalance.Eligible row (terms row) expected gen reserved ∧
    left + RestingBalance.held row (terms row) = reserved.toNat)

variable (im : BytesAt s p row.data) (len : row.data.length = 390) (fmt : Codec row)
include im len fmt

theorem prior (exec : BytesAt s r rec.data) (rl : rec.data.length = 124)
    (market : BytesAt s b listing.data) (ml : listing.data.length = 83) :
    Individual.prior p (atOffset p (terms row)) r b expected s = .ok () t ↔
    Matches row rec listing expected ∧ t = s := by
  have bound := IndividualRead.room fmt
  rw [← len] at bound
  have relation : readPubkey s (p+50) = readPubkey s (r+10) ↔ key row 50 = key rec 10 :=
    keyEq (asKey im 50 (by omega)) (asKey exec 10 (by omega))
  have which : (s.readU32 (p+148)).toNat = Wire.read row.data 148 4 := read32 im 148 (by omega)
  have id : (s.readU32 (b+42)).toNat = Wire.read listing.data 42 4 := read32 market 42 (by omega)
  have eq : s.readU32 (p+148) = s.readU32 (b+42) ↔
      Wire.read row.data 148 4 = Wire.read listing.data 42 4 := by
    rw [← UInt32.toNat_inj,which,id]
  have rev : loadU64 (atOffset p (terms row)) 8 s = .ok (word row (terms row+8)) s :=
    RestingBalance.readWord im bound 8 (by decide)
  rw [Individual.prior,bind rev,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,beq_iff_eq]
  constructor
  · rintro ⟨_,⟨same,rfl⟩,op⟩
    rw [bind (RestingBalance.status im bound)] at op
    split at op
    · rename_i yes
      exact ⟨⟨same,.inl yes⟩,((pure_ok_iff ..).mp op).2⟩
    · simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,loadU32_ok_iff,
        require_ok_iff,beq_iff_eq] at op
      obtain ⟨_,⟨link,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,v,h⟩ := op
      exact ⟨⟨same,.inr ⟨relation.mp link,eq.mp v⟩⟩,h⟩
  · rintro ⟨⟨same,ok⟩,h⟩
    refine ⟨s,⟨same,rfl⟩,?_⟩
    rw [bind (RestingBalance.status im bound)]
    split
    · exact (pure_ok_iff ..).mpr ⟨rfl,h⟩
    · rename_i no
      obtain ⟨link,v⟩ := ok.resolve_left no
      simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,loadU32_ok_iff,
        require_ok_iff,beq_iff_eq]
      exact ⟨_,⟨relation.mpr link,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,eq.mpr v,h⟩

theorem remaining :
    Individual.available (atOffset p (terms row)) expected gen reserved s = .ok out t ↔
      Prior row expected gen reserved out.toNat ∧ t = s := by
  have bound := IndividualRead.room fmt
  rw [← len] at bound
  rw [Individual.available,bind (RestingBalance.status im bound)]
  simp only [beq_iff_eq,Prior,Prepared]
  split
  · rename_i yes
    have no : ¬ RestingBalance.Eligible row (terms row) expected gen reserved := by
      intro ok
      have active := ok.2.2.1.1
      rw [yes] at active
      contradiction
    simp only [no,false_and,or_false,yes,true_and,pure_ok_iff,UInt64.toNat_inj]
  · rename_i no
    simp only [no,false_and,false_or,RestingBalance.complete im bound,and_assoc]

end Program.IndividualPrior
