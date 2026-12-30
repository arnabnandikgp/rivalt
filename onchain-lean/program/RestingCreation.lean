import RestingSlot

namespace Program.RestingCreation
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingCalc (creation capacity)
variable {s t : SvmState} {id sequence : UInt64} {num : UInt32} {isolated creating : Bool}
    {i j x y a b : Nat}

/-- Only the first 32 low-bit values name storage. The upper 58
bits carry the complete positive sequence, including on page reuse. -/
abbrev Located (seq id : Nat) :=
  0 < seq ∧ seq < 2^58 ∧ ∃ page row, page < 2 ∧ row < 16 ∧ id = seq*64 + page*16 + row

theorem high : (id >>> 6).toNat = id.toNat / 64 := by
  rw [UInt64.toNat_shiftRight,Nat.shiftRight_eq_div_pow]
  rfl

theorem low : (id &&& 63).toNat = id.toNat % 64 := by
  rw [UInt64.toNat_and]
  exact Nat.and_two_pow_sub_one_eq_mod id.toNat 6

theorem decode : creation sequence id s = .ok () t ↔
    Located sequence.toNat id.toNat ∧ t = s := by
  simp only [creation,require_ok_iff,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    UInt64.lt_iff_toNat_lt,← UInt64.toNat_inj,high,low,UInt64.toNat_zero,
    show (32:UInt64).toNat = 32 by rfl]
  apply and_congr_left
  intro _
  have := id.toNat_lt
  constructor
  · rintro ⟨⟨pos,seq⟩,small⟩
    exact ⟨pos,by omega,id.toNat % 64 / 16,id.toNat % 16,by omega,by omega,by omega⟩
  · rintro ⟨pos,fit,p,r,hp,hr,eq⟩
    omega

theorem unique (p r q j : Nat) (p2 : p < 2) (r16 : r < 16)
    (q2 : q < 2) (j16 : j < 16)
    (same : a*64 + p*16 + r = b*64 + q*16 + j) : a = b ∧ p = q ∧ r = j := by
  omega

theorem fresh (next : a < b) (earlier : Located a x) (later : Located b y) : x < y := by
  obtain ⟨_,_,p,r,_,_,_⟩ := earlier
  obtain ⟨_,_,q,i,_,_,_⟩ := later
  omega

theorem cap : capacity isolated creating num s = .ok () t ↔
    (isolated = true → creating = true → num.toNat < 32) ∧ t = s := by
  cases isolated <;> cases creating <;>
    simp [capacity,require_ok_iff,UInt32.lt_iff_toNat_lt] <;> rfl

end Program.RestingCreation
