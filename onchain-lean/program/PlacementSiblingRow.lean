import PlacementSiblingSplit

namespace Program.PlacementSiblingRow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementRequestTerms (Valid)
open PlacementPackedTrailer (ident rev)
open PlacementPostingSlot (number opening)
open PlacementPostingPrice (fee Amounts)
open PlacementOutputResult (Output)
open PlacementOutputLayout (page)
open PlacementOutputSaved (image)
open PlacementDestination (row)
open PlaceBinding (generation)
open OrderRights (Claim reserved)
open OrderRule (Active)
open PackedRule (offset claim claims explains)
variable {s w : SvmState} {p len height mask i retained cost total : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip src dst : Raw} {msg : Bytes} {book : PlacementBank.Rows} {j : Nat}

open PlacementSiblingBasis (index prior posted)
variable {pre post extra : List Claim}

open PackedRule (candidates terms orderId)
open MakerInitRule (part)
variable {data : Bytes}

def bytes (src : Raw) (j : Nat) := part src.data (offset j) 390

def count (data : Bytes) := Wire.read data 197 4

def decoded (data : Bytes) : Claim :=
  let n := 201 + count data * 44
  ⟨UInt64.ofNat (Wire.read data 42 8), (UInt64.ofNat (Wire.read data (n+40) 8)).toNat +
    (UInt64.ofNat (Wire.read data (n+48) 8)).toNat⟩

theorem slice (data : Bytes) (a width i n : Nat) (fit : i+n ≤ width) :
    Wire.read (part data a width) i n = Wire.read data (a+i) n := by
  rw [Wire.read,part,List.drop_take,List.drop_drop,List.take_take,Nat.min_eq_left (by omega)]
  rfl

theorem size (src : Raw) (j : Nat) : count (bytes src j) = candidates src j :=
  slice _ _ _ _ _ (by decide)

theorem decode (fit : count (bytes src j) ≤ 3) : decoded (bytes src j) = claim src j := by
  have small := (size src j) ▸ fit
  unfold decoded
  rw [size]
  simp only [bytes,slice _ _ 390 42 8 (by decide),
    slice _ _ 390 (201+(candidates src j*44+40)) 8 (by omega),
    slice _ _ 390 (201+(candidates src j*44+48)) 8 (by omega),claim,terms,orderId,CashWire.word,
    Nat.add_assoc]

theorem unchanged (eq : bytes dst j = bytes src j) (fit : candidates src j ≤ 3) :
    claim dst j = claim src j := by
  have cap : count (bytes src j) ≤ 3 := by rw [size];exact fit
  rw [← decode (src:=dst) (j:=j) (by rw [eq];exact cap),eq,decode cap]

end Program.PlacementSiblingRow
