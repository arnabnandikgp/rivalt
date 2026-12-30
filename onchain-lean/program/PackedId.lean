import PackedFields

namespace Program.PackedId
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedRule (offset orderId belongs)
open AccountImage (asByte asKey keyEq)
open PackedBytes (atOffset one eight addr)
variable {s t : SvmState} {p i : Ptr} {page : Raw} {j : Nat}

variable (im : BytesAt s p page.data) (len : page.data.length = 6349) (idx : j < 16)
include im len idx

omit im len idx in
theorem location (id : Ptr) (page : UInt8) (index : Ptr) (bound : index.toNat < 16) :
    (id >= 64 && (id &&& 63) == page.toUInt64*16+index) = true ↔
    64 ≤ id.toNat ∧ id.toNat % 64 = page.toNat*16+index.toNat := by
  have small := page.toNat_lt
  have low : (id &&& 63).toNat = id.toNat % 64 := by
    rw [UInt64.toNat_and];exact Nat.and_two_pow_sub_one_eq_mod _ 6
  have mul : (page.toUInt64 * 16).toNat = page.toNat*16 := by
    rw [UInt64.toNat_mul,UInt8.toNat_toUInt64,show (16:Ptr).toNat = 16 by rfl,
      Nat.mod_eq_of_lt (by omega)]
  rw [Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,ge_iff_le,UInt64.le_iff_toNat_le,
    ← UInt64.toNat_inj,low,u64_add_toNat_noWrap (by rw [mul];omega),mul]
  rfl

theorem identity (index : i.toNat = j) :
    PackedRead.identity p (atOffset p (offset j)) i s = .ok () t ↔
    belongs page j ∧ t = s := by
  have room : offset j + 390 ≤ page.data.length := by unfold offset;omega
  have m := keyEq (addr im (offset j) 10 (by change offset j+10+32 ≤ _;omega))
    (asKey im 10 (by omega))
  have k := keyEq (addr im (offset j) 50 (by change offset j+50+32 ≤ _;omega))
    (asKey im 42 (by omega))
  have v : s.readU8 (atOffset p (offset j)+8) = byte page (offset j+8) :=
    one im _ 8 (by change offset j+8 < _;omega)
  have b : s.readU8 (atOffset p (offset j)+9) = byte page (offset j+9) :=
    one im _ 9 (by change offset j+9 < _;omega)
  have bp : s.readU8 (p+9) = byte page 9 := asByte im 9 (by omega)
  have num : s.readU8 (p+106) = byte page 106 := asByte im 106 (by omega)
  have id : s.readU64 (atOffset p (offset j)+42) = orderId page j :=
    eight im _ 42 (by change offset j+42+8 ≤ _;omega)
  have live : readPubkey s (atOffset p (offset j)+10) = readPubkey s (p+10) ↔
      key page (offset j+10) = key page 10 := m
  have fin : readPubkey s (atOffset p (offset j)+50) = readPubkey s (p+42) ↔
      key page (offset j+50) = key page 42 := k
  have loc := location (orderId page j) (byte page 106) i (by omega)
  rw [index] at loc
  simp only [PackedRead.identity,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    loadU8_ok_iff,loadU64_ok_iff,require_ok_iff]
  constructor
  · rintro ⟨_,⟨ma,rfl⟩,_,⟨ip,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,⟨yes,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,h,rfl⟩
    rw [id,num,loc] at h
    rw [v,b,bp,Bool.and_eq_true,beq_iff_eq,beq_iff_eq] at yes
    exact ⟨⟨live.mp ma,fin.mp ip,yes.1,yes.2,h⟩,rfl⟩
  · rintro ⟨⟨ma,ip,ver,nonce,h⟩,rfl⟩
    refine ⟨_,⟨live.mpr ma,rfl⟩,_,⟨fin.mpr ip,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,
      _,_,⟨rfl,rfl⟩,_,⟨?_,rfl⟩,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,?_,rfl⟩
    · rw [v,b,bp,Bool.and_eq_true,beq_iff_eq,beq_iff_eq];exact ⟨ver,nonce⟩
    · rw [id,num,loc];exact h

end Program.PackedId
