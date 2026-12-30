import FirmClear

namespace Program.FirmPrior
open Venue Wire
open LeanSVM LeanSVM.Verify OwnerImage FundChunk
variable {s t u : SvmState} {p q : Ptr} {i n a b : Nat}

open FirmDecode MakerRegionInput
variable {book x y : Bytes} {len prior : Ptr}

def save (p q len prior : Ptr) : SolanaM Unit := do
  memcpy (p+187) (q+56) len
  if len < prior then
    FirmInstall.clear (p+187+len) ((prior-len)/12)

theorem start (im : BytesAt s p book) (width : book.length = 1750) :
    BytesAt s (p+187) (book.drop 187) := by
  have part := FundChunk.part im 187 (book.length-187) (by omega) (by omega)
  rw [List.take_of_length_le (by simp)] at part
  exact part

theorem checked (im : BytesAt s p book) (width : book.length = 1750)
    (valid : size (book.drop 187) ≤ 1563) :
    FirmInstall.terms p q len s = save p q len (UInt64.ofNat (size (book.drop 187))) s := by
  let t := book.drop 187
  have buf : BytesAt s (p+187) t := start im width
  have w : t.length = 1563 := by simp [t,width]
  have cap : bids t+asks t ≤ 128 := by change 27+12*(bids t+asks t) ≤ 1563 at valid;omega
  have a : (s.readU32 (p+206)).toUInt64 = UInt64.ofNat (bids t) := by
    apply UInt64.toNat_inj.mp
    rw [UInt32.toNat_toUInt64,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    have r := read32 buf 19 (by omega)
    rw [UInt64.add_assoc] at r
    exact r
  have pos : p+12*UInt64.ofNat (bids t)+210 = ptr (p+187) (23+12*bids t) := by
    rw [ptr,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.add_assoc p,
      UInt64.add_comm _ 210,← UInt64.add_assoc (p+187),UInt64.add_assoc p,UInt64.add_assoc p]
    rfl
  have b : (s.readU32 (p+12*UInt64.ofNat (bids t)+210)).toUInt64 = UInt64.ofNat (asks t) := by
    apply UInt64.toNat_inj.mp
    rw [pos,UInt32.toNat_toUInt64,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    exact read32 buf _ (by omega)
  have fit (n : Nat) (h : n ≤ 128) : (UInt64.ofNat n ≤ 128) := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    exact h
  have one : Owner.check (decide (UInt64.ofNat (bids t) ≤ 128)) s = .ok () s := by
    rw [decide_eq_true (fit _ (by omega))];rfl
  have two : Owner.check (decide (UInt64.ofNat (bids t+asks t) ≤ 128)) s = .ok () s := by
    rw [decide_eq_true (fit _ cap)];rfl
  rw [FirmInstall.terms,FirmLengths.wordThen,a,MakerClock.bind one,FirmLengths.wordThen,b,
    ← UInt64.ofNat_add,MakerClock.bind two]
  rw [size,UInt64.ofNat_add 27,UInt64.ofNat_mul]
  rfl

end Program.FirmPrior
