import PlacementSiblingFields

namespace Program.PlacementSiblingImage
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

open PlacementSiblingFields (left right headerSize order intentSize candidates held)

variable (fmt : PlaceShape.Format msg true)
include fmt

theorem rowCount :
    count (placed msg owner market signer id gen revision risk bump ++ a) = PlaceShape.rows msg := by
  have size := PlaceLayout.widthOf fmt owner market signer id gen revision risk bump
  have base : (header owner market signer id bump ++ intent msg).length = 201+PlaceShape.rows msg*44 := by
    rw [List.length_append,headerSize,intentSize fmt];omega
  rw [count,left (by omega),placed,left (by omega),show 197 = 114+83 by rfl,
    right headerSize,candidates fmt]

theorem fields :
    decoded (placed msg owner market signer id gen revision risk bump ++ a) =
      ⟨id,risk.toNat+(fee msg).toNat⟩ := by
  have size := PlaceLayout.widthOf fmt owner market signer id gen revision risk bump
  have base : (header owner market signer id bump ++ intent msg).length = 201+PlaceShape.rows msg*44 := by
    rw [List.length_append,headerSize,intentSize fmt];omega
  have part := held (gen:=gen) (revision:=revision) (qty:=PlaceTerms.word msg 68)
    (risk:=risk) (limit:=PlaceTerms.word msg 84)
  unfold decoded
  rw [rowCount fmt]
  dsimp only
  rw [left (a:=placed msg owner market signer id gen revision risk bump) (j:=42) (by omega),
    left (a:=placed msg owner market signer id gen revision risk bump) (j:=201+PlaceShape.rows msg*44+40)
      (by omega),
    left (a:=placed msg owner market signer id gen revision risk bump) (j:=201+PlaceShape.rows msg*44+48)
      (by omega),placed,left (j:=42) (by omega),left (j:=42) (by rw [headerSize];decide),order,
    right base,right base,part.1,part.2]
  rfl

theorem stored (policy : PlaceTerms.Policy msg) (book : PlacementBank.Rows) (cost : Ptr) :
    (image msg book cost).length = 390 ∧ count (image msg book cost) ≤ 3 ∧
    decoded (image msg book cost) = posted msg cost := by
  have small := (PlaceLayout.count policy).2
  unfold image PlaceSaved.stored
  refine ⟨?_,?_,fields fmt⟩
  · simp only [ite_true,List.length_append,List.length_drop,List.length_replicate,PlaceLayout.widthOf fmt]
    omega
  · rw [rowCount fmt];exact small

end Program.PlacementSiblingImage
