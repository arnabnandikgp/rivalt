import SweepFeesFold

namespace Program.SweepFeesPair
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)

variable {base : Bytes} {i j x y : Nat}
def pair (base : Bytes) (i x y : Nat) :=
  put (put base i (encode 8 x)) (i+8) (encode 8 y)

theorem sizeOfPair (fit : i+16 ≤ base.length) (x y : Nat) :
    (pair base i x y).length = base.length := by
  have h := (overwrite base (encode 8 x) i (by rw [width];omega)).1
  exact ((overwrite _ _ _ (by rw [width];omega)).1).trans h

theorem readPair (fit : i+16 ≤ base.length) (left : x < 2^64) (right : y < 2^64) :
    Wire.read (pair base i x y) i 8 = x ∧ Wire.read (pair base i x y) (i+8) 8 = y := by
  have h := (overwrite base (encode 8 x) i (by rw [width];omega)).1
  unfold pair
  refine ⟨?_,read_put _ _ _ _ (by omega) right⟩
  rw [disjointPut _ _ _ _ _ (by rw [width];omega) (.inl (by omega))]
  exact read_put _ _ _ _ (by omega) left

theorem other (fit : i+16 ≤ base.length) (x y k : Nat) (sep : j+k ≤ i ∨ i+16 ≤ j) :
    Wire.read (pair base i x y) j k = Wire.read base j k := by
  have h := (overwrite base (encode 8 x) i (by rw [width];omega)).1
  unfold pair
  rw [disjointPut _ _ _ _ _ (by rw [width];omega) (by rw [width];omega),
    disjointPut _ _ _ _ _ (by rw [width];omega) (by rw [width];omega)]

def transferred (b : Bundle) :=
  pair b.l.raw.data 44 (active b-atoms b) (posted b+atoms b-payout b)
def split (b : Bundle) := pair b.f.raw.data 44 (protocol b+retained b) 0
def staged (b : Bundle) := put (split b) 60 [UInt8.ofNat (fraction b)]

theorem transferredLen (wide : 76 ≤ b.l.raw.data.length) :
    (transferred b).length = b.l.raw.data.length := sizeOfPair (by omega) _ _
theorem splitLen (wide : 69 ≤ b.f.raw.data.length) :
    (split b).length = b.f.raw.data.length := sizeOfPair (by omega) _ _
theorem stagedLen (wide : 69 ≤ b.f.raw.data.length) :
    (staged b).length = b.f.raw.data.length :=
  (overwrite _ _ _ (by rw [splitLen wide];simp;omega)).1.trans (splitLen wide)
theorem transferSeq (wide : 76 ≤ b.l.raw.data.length) :
    Wire.read (transferred b) 68 8 = lseq b := other (by omega) _ _ _ (.inr (by decide))
theorem stagedSeq (wide : 69 ≤ b.f.raw.data.length) :
    Wire.read (staged b) 61 8 = fseq b := by
  unfold staged
  rw [disjointPut _ _ _ _ _ (by rw [splitLen wide];simp;omega) (.inr (by simp))]
  exact other (by omega) _ _ _ (.inr (by decide))

end Program.SweepFeesPair
