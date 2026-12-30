import PackedId

namespace Program.PackedAmount
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedRule (offset terms claim codec opened)
open CollectSequence (bind)
open PackedWalk (fits)
open PackedBytes (atOffset one eight)
variable {s t : SvmState} {p amount : Ptr} {page : Raw} {j : Nat}

variable (im : BytesAt s p page.data) (len : page.data.length = 6349) (idx : j < 16)
include im len idx

omit im len idx in
theorem sum (risk fee v : Ptr) :
    (fee ≤ 0xffffffffffffffff-risk ∧ v = risk+fee) ↔ v.toNat = risk.toNat+fee.toNat := by
  rw [fits]
  constructor
  · rintro ⟨h,rfl⟩;exact u64_add_toNat_noWrap h
  · intro eq
    have h := eq ▸ v.toNat_lt
    exact ⟨h,UInt64.toNat_inj.mp (eq.trans (u64_add_toNat_noWrap h).symm)⟩

theorem decode (ok : codec page j) :
    PackedRead.amount (atOffset p (terms page j)) s = .ok amount t ↔
      opened page j ∧ amount.toNat = (claim page j).held ∧ t = s := by
  have small := ok.2.2.2.2.2
  have bound : terms page j+57 ≤ page.data.length := by unfold terms offset;omega
  have w16 : loadU64 (atOffset p (terms page j)) 16 s =
      .ok (word page (terms page j+16)) s :=
    (loadU64_ok_iff ..).mpr ⟨(eight im (terms page j) 16
      (by change terms page j+16+8 ≤ _;omega)).symm,rfl⟩
  have w24 : loadU64 (atOffset p (terms page j)) 24 s =
      .ok (word page (terms page j+24)) s :=
    (loadU64_ok_iff ..).mpr ⟨(eight im (terms page j) 24
      (by change terms page j+24+8 ≤ _;omega)).symm,rfl⟩
  have w32 : loadU64 (atOffset p (terms page j)) 32 s =
      .ok (word page (terms page j+32)) s :=
    (loadU64_ok_iff ..).mpr ⟨(eight im (terms page j) 32
      (by change terms page j+32+8 ≤ _;omega)).symm,rfl⟩
  have w40 : loadU64 (atOffset p (terms page j)) 40 s =
      .ok (word page (terms page j+40)) s :=
    (loadU64_ok_iff ..).mpr ⟨(eight im (terms page j) 40
      (by change terms page j+40+8 ≤ _;omega)).symm,rfl⟩
  have w48 : loadU64 (atOffset p (terms page j)) 48 s =
      .ok (word page (terms page j+48)) s :=
    (loadU64_ok_iff ..).mpr ⟨(eight im (terms page j) 48
      (by change terms page j+48+8 ≤ _;omega)).symm,rfl⟩
  have state : loadU8 (atOffset p (terms page j)) 56 s = .ok (byte page (terms page j+56)) s :=
    (loadU8_ok_iff ..).mpr ⟨(one im (terms page j) 56
      (by change terms page j+56 < _;omega)).symm,rfl⟩
  rw [PackedRead.amount,bind w16,bind w24,bind w32,bind w40,bind w48,bind state]
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff,
    Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,opened,claim]
  constructor
  · rintro ⟨_,⟨⟨⟨⟨a,b⟩,c⟩,d⟩,rfl⟩,_,⟨cap,rfl⟩,eq,rfl⟩
    exact ⟨⟨a,b,c,d⟩,(sum ..).mp ⟨cap,eq⟩,rfl⟩
  · rintro ⟨⟨a,b,c,d⟩,eq,rfl⟩
    obtain ⟨cap,add⟩ := (sum ..).mpr eq
    exact ⟨_,⟨⟨⟨⟨a,b⟩,c⟩,d⟩,rfl⟩,_,⟨cap,rfl⟩,add,rfl⟩

end Program.PackedAmount
