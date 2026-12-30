import PackedBytes

namespace Program.PackedFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedRule (offset candidates terms codec)
open PackedBytes (atOffset one four disc)
variable {s t : SvmState} {p q : Ptr} {page : Raw} {j : Nat}

variable (im : BytesAt s p page.data) (len : page.data.length = 6349) (idx : j < 16)
include im len idx

theorem fields :
    PackedRead.fields (atOffset p (offset j)) s = .ok q t ↔
      codec page j ∧ q = atOffset p (terms page j) ∧ t = s := by
  have room : offset j+390 ≤ page.data.length := by unfold offset;omega
  have a : s.readU8 (atOffset p (offset j)+152) = byte page (offset j+152) :=
    one im _ 152 (by change offset j+152 < _;omega)
  have b : s.readU8 (atOffset p (offset j)+153) = byte page (offset j+153) :=
    one im _ 153 (by change offset j+153 < _;omega)
  have c : s.readU8 (atOffset p (offset j)+154) = byte page (offset j+154) :=
    one im _ 154 (by change offset j+154 < _;omega)
  have d : s.readU8 (atOffset p (offset j)+155) = byte page (offset j+155) :=
    one im _ 155 (by change offset j+155 < _;omega)
  have n : (s.readU32 (atOffset p (offset j)+197)).toNat = candidates page j :=
    four im _ 197 (by change offset j+197+4 ≤ _;omega)
  have tag := disc im (offset j) (by omega)
  have nonzero : s.readU64 (atOffset p (offset j)) = 0x68becf5a2b41977d →
      s.readU64 (atOffset p (offset j)) ≠ 0 := by intro h;rw [h];decide
  simp only [PackedRead.fields,bind_ok_iff,OwnerContext.one,loadU64_ok_iff,require_ok_iff,
    loadU8_ok_iff,loadU32_ok_iff,pure_ok_iff]
  have limit : s.readU32 (atOffset p (offset j)+197) ≤ 3 ↔ candidates page j ≤ 3 := by
    rw [UInt32.le_iff_toNat_le,n];rfl
  constructor
  · rintro ⟨_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨discOk,rfl⟩,
      _,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨bools,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨small,rfl⟩,dest,rfl⟩
    simp only [a,b,c,d,Bool.and_eq_true,decide_eq_true_eq,and_assoc] at bools
    rw [UInt64.add_zero,beq_iff_eq] at discOk
    rw [PackedBytes.tail,n] at dest
    exact ⟨⟨tag.mp discOk,bools.1,bools.2.1,bools.2.2.1,bools.2.2.2,
      limit.mp (of_decide_eq_true small)⟩,dest,rfl⟩
  · rintro ⟨⟨tagOk,ha,hb,hc,hd,small⟩,rfl,rfl⟩
    refine ⟨_,_,⟨rfl,rfl⟩,_,⟨?_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨?_,rfl⟩,
      _,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨?_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨decide_eq_true (limit.mpr small),rfl⟩,?_,rfl⟩
    · rw [UInt64.add_zero];exact bne_iff_ne.mpr (nonzero (tag.mpr tagOk))
    · rw [UInt64.add_zero];exact beq_iff_eq.mpr (tag.mpr tagOk)
    · simp only [a,b,c,d,Bool.and_eq_true,decide_eq_true_eq,and_assoc];exact ⟨ha,hb,hc,hd⟩
    · rw [PackedBytes.tail,n];rfl

end Program.PackedFields
