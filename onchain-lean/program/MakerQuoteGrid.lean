import MakerQuoteRegion

namespace Program.MakerQuoteGrid
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerRegionInput (ptr)
variable {x : Bytes} {k c : Nat} {s : SvmState} {p : Ptr}

theorem eight (f : Nat → Nat) :
    UInt64.ofNat (((List.range 8).map f).sum) =
      UInt64.ofNat (f 0) + UInt64.ofNat (f 1) + UInt64.ofNat (f 2) + UInt64.ofNat (f 3) +
      UInt64.ofNat (f 4) + UInt64.ofNat (f 5) + UInt64.ofNat (f 6) + UInt64.ofNat (f 7) := by
  rw [show List.range 8 = [0,1,2,3,4,5,6,7] by rfl]
  simp only [List.map_cons,List.map_nil,List.sum_cons,List.sum_nil,Nat.add_zero,
    UInt64.ofNat_add,UInt64.add_assoc]

theorem offsets (im : BytesAt s p x) (width : k+192 ≤ x.length)
    (lad : MakerShape.Ladder x k c) (q : Ptr) :
    MakerQuoteMath.offsets (ptr p k) q s =
        .ok (UInt64.ofNat (MakerQuoteRule.offsets x k q.toNat)) s := by
  have h (i : Nat) (idx : i < 8) := (MakerQuoteRegion.read im width lad idx q).1
  erw [MakerQuoteMath.offsets,
    MakerClock.bind (h 0 (by decide)),MakerClock.bind (h 1 (by decide)),
    MakerClock.bind (h 2 (by decide)),MakerClock.bind (h 3 (by decide)),
    MakerClock.bind (h 4 (by decide)),MakerClock.bind (h 5 (by decide)),
    MakerClock.bind (h 6 (by decide)),MakerClock.bind (h 7 (by decide))]
  rw [MakerQuoteRule.offsets,eight]
  rfl

theorem spread (im : BytesAt s p x) (width : k+192 ≤ x.length)
    (lad : MakerShape.Ladder x k c) (q : Ptr) :
    MakerQuoteMath.spread (ptr p k) q s =
        .ok (UInt64.ofNat (MakerQuoteArea.spread x k q.toNat)) s := by
  have h (i : Nat) (idx : i < 8) := (MakerQuoteRegion.read im width lad idx q).2
  erw [MakerQuoteMath.spread,
    MakerClock.bind (h 0 (by decide)),MakerClock.bind (h 1 (by decide)),
    MakerClock.bind (h 2 (by decide)),MakerClock.bind (h 3 (by decide)),
    MakerClock.bind (h 4 (by decide)),MakerClock.bind (h 5 (by decide)),
    MakerClock.bind (h 6 (by decide)),MakerClock.bind (h 7 (by decide))]
  rw [MakerQuoteArea.spread,eight]
  rfl

end Program.MakerQuoteGrid
