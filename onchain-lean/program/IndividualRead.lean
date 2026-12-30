import Individual
import TradeAdmission

namespace Program.IndividualRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedBytes (atOffset)
open CollectSequence (bind)
open Governance (field)
variable {s t : SvmState} {p out : Ptr} {row : Raw}

def count (row : Raw) := Wire.read row.data 197 4

def terms (row : Raw) := 201 + count row * 44

def Codec (row : Raw) :=
  field row 0 8 = [125,151,65,43,90,207,190,104] ∧
    byte row 152 ≤ 1 ∧ byte row 153 ≤ 1 ∧ byte row 154 ≤ 1 ∧
    byte row 155 ≤ 1 ∧ count row ≤ 3

theorem room (ok : Codec row) : terms row + 57 ≤ 390 := by
  have := ok.2.2.2.2.2
  unfold terms
  omega

theorem address (p : Ptr) (n : UInt32) :
    p+201+n.toUInt64*44 = atOffset p (201+n.toNat*44) := by
  simpa only [atOffset,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Nat.zero_add] using PackedBytes.tail p 0 n

theorem fields (im : BytesAt s p row.data) (len : row.data.length = 390) :
    Individual.fields p s = .ok out t ↔ Codec row ∧ out = atOffset p (terms row) ∧ t = s := by
  have a : s.readU8 (p+152) = byte row 152 := AccountImage.asByte im 152 (by omega)
  have b : s.readU8 (p+153) = byte row 153 := AccountImage.asByte im 153 (by omega)
  have c : s.readU8 (p+154) = byte row 154 := AccountImage.asByte im 154 (by omega)
  have d : s.readU8 (p+155) = byte row 155 := AccountImage.asByte im 155 (by omega)
  have n : (s.readU32 (p+197)).toNat = count row := read32 im 197 (by omega)
  have tag : s.readU64 (p+0) = 0x68becf5a2b41977d ↔
      field row 0 8 = [125,151,65,43,90,207,190,104] := PackedBytes.disc im 0 (by omega)
  have limit : s.readU32 (p+197) ≤ 3 ↔ count row ≤ 3 := by
    rw [UInt32.le_iff_toNat_le,n];rfl
  rw [Individual.fields,bind (RouteRule.wordLoad ..)]
  simp only [bind_ok_iff,OwnerContext.one,loadU8_ok_iff,loadU32_ok_iff,pure_ok_iff,
    require_ok_iff,Bool.and_eq_true,beq_iff_eq,tag,decide_eq_true_eq]
  constructor
  · rintro ⟨_,⟨disc,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨bools,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨small,rfl⟩,dest,rfl⟩
    rw [a,b,c,d] at bools
    rw [address,n] at dest
    exact ⟨⟨disc,bools.1.1.1,bools.1.1.2,bools.1.2,bools.2,limit.mp small⟩,dest,rfl⟩
  · rintro ⟨⟨disc,ha,hb,hc,hd,small⟩,rfl,rfl⟩
    refine ⟨_,⟨disc,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨?_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨limit.mpr small,rfl⟩,?_,rfl⟩
    · rw [a,b,c,d];exact ⟨⟨⟨ha,hb⟩,hc⟩,hd⟩
    · rw [address,n];rfl

end Program.IndividualRead
