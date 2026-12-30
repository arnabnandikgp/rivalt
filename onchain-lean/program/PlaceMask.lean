import PlaceSaved

namespace Program.PlaceMask
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundChunk (Chunk)

def setLive (mask : UInt16) (i : Ptr) (active : Bool) :=
  let bit := (1 : UInt64) <<< i
  (if active then mask.toUInt64 ||| bit else mask.toUInt64 &&& (0xffff ^^^ bit)).toUInt16

theorem bits (mask : UInt16) (i : Ptr) (active : Bool) (bound : i.toNat < 16)
    (j : Nat) (valid : j < 16) :
    (setLive mask i active).toNat.testBit j =
      if i.toNat = j then active else mask.toNat.testBit j := by
  have bit : ((1:UInt64) <<< i).toNat.testBit j = decide (i.toNat = j) := by
    rw [UInt64.toNat_shiftLeft,UInt64.toNat_one,Nat.mod_eq_of_lt (by omega : i.toNat < 64),
      Nat.testBit_mod_two_pow,decide_eq_true (by omega : j < 64),Bool.true_and,
      Nat.shiftLeft_eq,Nat.one_mul,Nat.testBit_two_pow]
  cases active <;> simp only [setLive,Bool.false_eq_true,ite_true,ite_false,
    UInt64.toNat_toUInt16,Nat.testBit_mod_two_pow,decide_eq_true valid,Bool.true_and,
    UInt64.toNat_or,UInt64.toNat_and,UInt64.toNat_xor,UInt16.toNat_toUInt64,
    Nat.testBit_or,Nat.testBit_and,Nat.testBit_xor,bit,
    show (0xffff:UInt64).toNat = 2^16-1 by rfl,Nat.testBit_two_pow_sub_one]
  all_goals by_cases yes : i.toNat = j <;> simp [yes]

theorem mark {s : SvmState} {page i : Ptr} {data : Bytes} (image : BytesAt s page data)
    (wide : 109 ≤ data.length) (bound : i.toNat < 16) (active : Bool) :
    ∃ t next, PlaceRow.mark page i active s = .ok () t ∧
      Chunk s t (page+107) 2 (encode 2 (UInt16.toNat next)) ∧
      ∀ j, j < 16 → next.toNat.testBit j =
        if i.toNat = j then active else (Wire.read data 107 2).testBit j := by
  let mask := s.readU16 (page+107)
  have val : mask.toNat = Wire.read data 107 2 := OwnerRead.read16 image 107 wide
  have room := image.fits
  have addr : (page+107).toNat = page.toNat+107 :=
    u64_add_ofNat_toNat_noWrap (k := 107) (by omega)
  have c := FundChunk.half s (page+107) (setLive mask i active) (by omega)
  refine ⟨_,_,rfl,c,?_⟩
  rw [← val]
  exact bits mask i active bound

end Program.PlaceMask
