import PlacementIndividualOutput
import PlacementSiblingFields
import CrossApproval

namespace Program.PlacementIndividualOutputHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts
open Governance (asBytes field)
open PlaceLayout (header placed)
open PlacementSiblingFields (left right headerSize order)
open PlacementIndividualOutput (image)
open PlaceBinding (generation)
open CrossApproval (revision)

variable {msg a b : Bytes} {margin financial signer : Key} {risk : Ptr} {old : Raw} {k : Nat}

/-- The individual writer takes its id and bump from the prior row, its
generation from the signed message, and advances the signed revision. -/
def row (old : Raw) (msg : Bytes) (margin financial signer : Key) (risk : Ptr) : Raw :=
  let data := image old.data msg margin financial signer (word old 42)
    (generation msg) (revision msg+1) risk (byte old 9)
  { old with data := data }

theorem readKey (size : a.length = k) (address : Key) (b : Bytes) :
    BitVec.ofNat 256 (Wire.read (a ++ asBytes address ++ b) k 32) = address := by
  rw [List.append_assoc,← Nat.add_zero k,right size,left (by rw [asBytes,width];decide),
    Wire.read,List.drop_zero,List.take_of_length_le (by rw [asBytes,width];exact Nat.le_refl _),
    asBytes,roundTrip _ _ address.isLt,BitVec.ofNat_toNat]
  simp

theorem keys (margin financial signer : Key) (id : Ptr) (bump : UInt8) (b : Bytes) :
    let data := header margin financial signer id bump ++ b
    BitVec.ofNat 256 (Wire.read data 10 32) = margin ∧
      BitVec.ofNat 256 (Wire.read data 50 32) = financial ∧
      BitVec.ofNat 256 (Wire.read data 82 32) = signer := by
  dsimp only [header]
  refine ⟨?_,?_,?_⟩
  · rw [List.append_assoc _ (asBytes signer),List.append_assoc _ (asBytes financial),
      List.append_assoc _ (encode 8 id.toNat)]
    exact readKey rfl _ _
  · rw [List.append_assoc _ (asBytes signer)]
    exact readKey (by simp only [List.length_append,List.length_cons,List.length_nil,asBytes,width]) _ _
  · exact readKey (by simp only [List.length_append,List.length_cons,List.length_nil,asBytes,width]) _ _

structure Identity (after before : Raw) (margin financial signer : Key) : Prop where
  tag : field after 0 8 = [125,151,65,43,90,207,190,104]
  ver : byte after 8 = 7
  bump : byte after 9 = byte before 9
  owner : key after 10 = margin
  id : word after 42 = word before 42
  market : key after 50 = financial
  actor : key after 82 = signer

theorem identity (old : Raw) (msg : Bytes) (margin financial signer : Key) (risk : Ptr) :
    Identity (row old msg margin financial signer risk) old margin financial signer := by
  constructor
  · rfl
  · rfl
  · change UInt8.ofNat ((byte old 9).toNat + 256 * 0) = byte old 9
    rw [Nat.mul_zero,Nat.add_zero,UInt8.ofNat_toNat]
  · simp only [row,image,PlaceSaved.stored,key,placed,List.append_assoc]
    apply (keys margin financial signer (word old 42) (byte old 9) _).1
  · simp only [row,image,PlaceSaved.stored,word,placed,List.append_assoc]
    rw [left (by rw [headerSize];decide),order]
  · simp only [row,image,PlaceSaved.stored,key,placed,List.append_assoc]
    apply (keys margin financial signer (word old 42) (byte old 9) _).2.1
  · simp only [row,image,PlaceSaved.stored,key,placed,List.append_assoc]
    apply (keys margin financial signer (word old 42) (byte old 9) _).2.2

end Program.PlacementIndividualOutputHeader
