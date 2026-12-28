import BankSpan

namespace Program.BankTable
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

/-! Read a variable number of serialized records in their original
order. A projection at an index is only used with a membership proof. -/
def descriptor (xs : List SerializedAccSpec) (i : Nat) : SerializedAccSpec :=
  xs[i]?.getD {}

def record (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) :=
  raw s (accPtr p xs i) (descriptor xs i)

def records (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  (List.range xs.length).map (record s p xs)

theorem member (hi : i < xs.length) : xs[i]? = some (descriptor xs i) := by
  simp [descriptor,hi]

theorem count : (records s p xs).length = xs.length := by simp [records]

theorem readAt (hi : i < xs.length) : (records s p xs)[i]? = some (record s p xs i) := by
  simp [records,hi]

theorem size : (record s p xs i).data.length = (descriptor xs i).dataLen.toNat :=
  length ..

structure Table (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Prop where
  wire : ValidSerializedInput s p xs len
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  original : ∀ k, k < xs.length → (descriptor xs k).isDup = false

structure Data (xs : List SerializedAccSpec) (i n : Nat) : Prop where
  index : i < xs.length
  width : (descriptor xs i).dataLen.toNat = n
  passive : (descriptor xs i).isExecutable = 0

variable (h : Table s p xs len)
include h

theorem slot (hi : i < xs.length) :
    BankSlot.Slot s (accPtr p xs i) (record s p xs i) (descriptor xs i).lamports :=
  (BankSlot.setup h.wire h.below (member hi) (h.original _ hi)).1

theorem image (info : Data xs i n) :
    GovernInput.Image s (accPtr p xs i) (record s p xs i) :=
  (slot h info.index).image h.below (by
    change ((descriptor xs i).isExecutable != 0) = false
    rw [info.passive]
    rfl)

theorem bound (hi : i < xs.length) :
    BankSpan.Bounds (accPtr p xs i) (accPtr p xs (i+1)) (descriptor xs i).dataLen.toNat :=
  BankSpan.bounds h.wire (member hi) (h.original _ hi)

theorem tail (info : Data xs i n) :
    (data p xs i).toNat+n ≤ (OwnerPair.message p xs).toNat := by
  rw [← info.width]
  exact (BankSlot.setup h.wire h.below (member info.index) (h.original _ info.index)).2

theorem next (info : Data xs i n) (more : i+1 < xs.length) :
    (data p xs i).toNat+n ≤ (data p xs (i+1)).toNat := by
  rw [← info.width]
  exact (BankSpan.disjoint (bound h info.index) (bound h more)).2

end Program.BankTable
