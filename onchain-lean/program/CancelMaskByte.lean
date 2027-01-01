import CancelMaskResult

/-! The Lean store writes the 16-bit active mask. Rust's packed writer
changes only byte 107 + slot / 8. Compare both resulting memory images. -/
namespace Program.CancelMaskByte
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
open CancelMaskResult (Effect)
variable {s t : SvmState} {page i : Ptr} {b k : Nat}

def cleared (old : UInt8) (bit : Nat) :=
  old &&& (0xff ^^^ ((1 : UInt8) <<< UInt8.ofNat bit))

theorem bits (old : UInt8) (bit : Nat) (bound : bit < 8) (low : k < 8) :
    (cleared old bit).toNat.testBit k =
      if bit = k then false else old.toNat.testBit k := by
  have shift : ((1 : UInt8) <<< UInt8.ofNat bit).toNat.testBit k = decide (bit = k) := by
    rw [UInt8.toNat_shiftLeft,UInt8.toNat_one,UInt8.toNat_ofNat',
      Nat.mod_eq_of_lt (by omega : bit < 2^8),Nat.mod_eq_of_lt bound,
      Nat.testBit_mod_two_pow,decide_eq_true low,Bool.true_and,
      Nat.shiftLeft_eq,Nat.one_mul,Nat.testBit_two_pow]
  rw [cleared,UInt8.toNat_and,UInt8.toNat_xor,Nat.testBit_and,Nat.testBit_xor,shift,
    show (0xff : UInt8).toNat = 2^8-1 by rfl,Nat.testBit_two_pow_sub_one]
  by_cases same : bit = k <;> simp [low,same]

theorem byte (s : SvmState) (p : Ptr) (small : b < 2) (low : k < 8) :
    (s.mem (p+UInt64.ofNat b)).toNat.testBit k = (s.readU16 p).toNat.testBit (8*b+k) := by
  rw [← MemBytes.readU16_mem_byte s p small,UInt16.toNat_toUInt8,UInt16.toNat_shiftRight,
    UInt16.toNat_ofNat',Nat.mod_eq_of_lt (by omega : 8*b < 2^16),
    Nat.mod_eq_of_lt (by omega : 8*b < 16),Nat.testBit_mod_two_pow,
    decide_eq_true low,Bool.true_and,Nat.testBit_shiftRight]

theorem ext {x y : UInt8} (eq : ∀ k, k < 8 → x.toNat.testBit k = y.toNat.testBit k) : x = y := by
  apply UInt8.toNat_inj.mp
  apply Nat.eq_of_testBit_eq
  intro k
  by_cases low : k < 8
  · exact eq _ low
  · have large : 2^8 ≤ 2^k := Nat.pow_le_pow_right (by decide) (by omega)
    rw [Nat.testBit_lt_two_pow (Nat.lt_of_lt_of_le x.toNat_lt large),
      Nat.testBit_lt_two_pow (Nat.lt_of_lt_of_le y.toNat_lt large)]

theorem changed (effect : Effect s t page i) (half : b < 2) :
    t.mem (page+107+UInt64.ofNat b) =
      if b = i.toNat / 8 then cleared (s.mem (page+107+UInt64.ofNat b)) (i.toNat % 8)
      else s.mem (page+107+UInt64.ofNat b) := by
  apply ext
  intro k low
  rw [byte _ _ half low]
  split
  · next hit =>
    rw [bits _ _ (by omega) low,byte _ _ half low]
    split
    · next atBit => rw [show 8*b+k = i.toNat by omega,effect.cleared]
    · exact effect.sibling _ (by omega) (by omega)
  · rw [byte _ _ half low]
    exact effect.sibling _ (by omega) (by omega)

theorem rust (room : page.toNat+109 ≤ 2^64) (small : i.toNat < 16)
    (ok : CancelMask.clear page i s = .ok () t) (z : Ptr) :
    t.mem z = if z.toNat = page.toNat+107+i.toNat/8 then cleared (s.mem z) (i.toNat%8)
      else s.mem z := by
  have effect := CancelMaskResult.stored room small ok
  by_cases away : z.toNat < page.toNat+107 ∨ page.toNat+109 ≤ z.toNat
  · rw [effect.keep z away,ite_eq_right (by omega)]
  let b := z.toNat-(page.toNat+107)
  have half : b < 2 := by unfold b;omega
  have atMask : (page+107).toNat = page.toNat+107 :=
    u64_add_ofNat_toNat_noWrap (k:=107) (by omega)
  have addr : (page+107+UInt64.ofNat b).toNat = page.toNat+107+b := by
    rw [u64_add_ofNat_toNat_noWrap (by omega),atMask]
  have eq : z = page+107+UInt64.ofNat b :=
    UInt64.toNat_inj.mp (by rw [addr];unfold b;omega)
  rw [eq,addr,changed effect half]
  simp only [Nat.add_left_cancel_iff]

end Program.CancelMaskByte
