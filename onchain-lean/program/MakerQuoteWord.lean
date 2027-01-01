import MakerQuoteTotal

namespace Program.MakerQuoteWord
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
/- The executable carries signed changes in unsigned words. Interpret the
modular arithmetic first, then remove the modulus only at an actual guard. -/
def word (x : Int) : Ptr := UInt64.ofBitVec (BitVec.ofInt 64 x)

theorem add (x y : Int) : word x + word y = word (x+y) := by
  apply UInt64.toBitVec_inj.mp
  rw [UInt64.toBitVec_add,word,word,word,BitVec.ofInt_add]

theorem sub (x y : Int) : word x - word y = word (x-y) := by
  apply UInt64.toBitVec_inj.mp
  simp only [word,UInt64.toBitVec_sub,UInt64.toBitVec_ofBitVec,Int.sub_eq_add_neg,
    BitVec.ofInt_add,BitVec.ofInt_neg,BitVec.sub_eq_add_neg]

theorem mul (x y : Int) : word x * word y = word (x*y) := by
  apply UInt64.toBitVec_inj.mp
  rw [UInt64.toBitVec_mul,word,word,word,BitVec.ofInt_mul]

theorem nat (n : Nat) : UInt64.ofNat n = word n := by
  rw [word,BitVec.ofInt_natCast]
  rfl

theorem signed (x : Ptr) : word x.toBitVec.toInt = x := by
  rw [word,BitVec.ofInt_toInt]

theorem unsigned (x : Ptr) : word x.toNat = x := by
  rw [← nat,UInt64.ofNat_toNat]

theorem value (x : Int) :
    (word x).toNat = (x % 18446744073709551616).toNat := by
  rw [word,UInt64.toNat_ofBitVec,BitVec.toNat_ofInt]
  rfl

theorem small {x : Int} (lo : 0 ≤ x) (hi : x < 18446744073709551616) :
    ((word x).toNat : Int) = x := by
  rw [value,Int.emod_eq_of_lt lo hi,Int.toNat_of_nonneg lo]

theorem price {x : Int} (lo : -1000000000000 ≤ x) (hi : x ≤ 1000000000000) :
    (0 < word x && word x ≤ 1000000) = MakerQuoteRule.priced x := by
  apply Bool.eq_iff_iff.mpr
  simp [MakerQuoteRule.priced,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,value]
  omega

end Program.MakerQuoteWord
