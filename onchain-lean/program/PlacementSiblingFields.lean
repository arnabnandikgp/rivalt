import PlacementSiblingRow

namespace Program.PlacementSiblingFields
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

open PlacementSiblingRow (bytes count decoded slice)
open MakerInitRule (part)
open Governance (asBytes)
open PlaceLayout (header intent balances placed)
variable {a b c : Bytes} {id gen revision qty risk limit : Ptr}
    {owner market signer : Key} {bump : UInt8} {n k : Nat}

theorem left (fit : j+n ≤ a.length) : Wire.read (a++b) j n = Wire.read a j n := by
  rw [Wire.read,List.drop_append_of_le_length (by omega),
    List.take_append_of_le_length (by rw [List.length_drop];omega)]
  rfl

theorem right (size : a.length = k) : Wire.read (a++b) (k+j) n = Wire.read b j n := by
  rw [Wire.read,← size,← List.drop_drop,List.drop_left];rfl

theorem field (size : a.length = j) (v : UInt64) (b : Bytes) :
    UInt64.ofNat (Wire.read (a ++ encode 8 v.toNat ++ b) j 8) = v := by
  rw [List.append_assoc,← Nat.add_zero j,right size,left (by rw [width];decide),Wire.read,List.drop_zero,
    List.take_of_length_le (by rw [width];exact Nat.le_refl _),roundTrip _ _ v.toNat_lt,UInt64.ofNat_toNat]

theorem headerSize : (header owner market signer id bump).length = 114 := by
  simp only [header,List.length_append,List.length_cons,List.length_nil,asBytes,width]

theorem order :
    UInt64.ofNat (Wire.read (header owner market signer id bump) 42 8) = id := by
  rw [header,List.append_assoc _ (asBytes market)]
  exact field (by simp only [List.length_append,List.length_cons,List.length_nil,asBytes,width]) _ _

theorem intentSize (fmt : PlaceShape.Format msg true) :
    (intent msg).length = 87 + PlaceShape.rows msg*44 := by
  have size : 144 + PlaceShape.rows msg*44 + 16 ≤ msg.length := fmt.2.2
  simp only [intent,List.length_append,part,List.length_take,List.length_drop]
  omega

theorem candidates (fmt : PlaceShape.Format msg true) :
    Wire.read (intent msg) 83 4 = PlaceShape.rows msg := by
  have len := PlaceShape.fits fmt
  unfold intent
  rw [show 83 = 67+16 by rfl,right (k:=67) (by
    simp only [List.length_append,part,List.length_take,List.length_drop];omega),slice _ _ _ _ _ (by omega)]
  rfl

theorem held :
    UInt64.ofNat (Wire.read (balances gen revision qty risk limit) 40 8) = risk ∧
    UInt64.ofNat (Wire.read (balances gen revision qty risk limit) 48 8) = limit := by
  unfold balances
  constructor
  · rw [List.append_assoc _ (encode 8 limit.toNat)]
    exact field (by simp only [List.length_append,width]) _ _
  · exact field (by simp only [List.length_append,width]) _ _

end Program.PlacementSiblingFields
