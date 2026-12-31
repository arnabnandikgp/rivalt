import PlacementEntry
import PlaceDecode
import ProducerRoute

namespace Program.PlacementRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open MakerRoute (num countEq)
open PlacementEntry (run request)
open PlaceShape (Format selector)
variable {s t : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec} {packed : Bool}

def body (p len height : Ptr) (xs : List SerializedAccSpec) :=
  request (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4)
    (accPtr p xs 5) (accPtr p xs 6) (accPtr p xs 7) (accPtr p xs 8) (accPtr p xs 9)
    (accPtr p xs 10) (OwnerPair.message p xs) len (OwnerPair.program p xs len)
    (UInt64.ofNat xs.length) height

def headers (p len : Ptr) (xs : List SerializedAccSpec) :=
  PlacementEntry.fixed (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4)
    (accPtr p xs 5) (accPtr p xs 6) (accPtr p xs 7) (accPtr p xs 8) (accPtr p xs 9)
    (OwnerPair.program p xs len)

def commit (p len : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  PlacementEntry.place (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4)
    (accPtr p xs 5) (accPtr p xs 6) (accPtr p xs 7) (accPtr p xs 8) (accPtr p xs 9)
    (accPtr p xs 10) (OwnerPair.message p xs) len (OwnerPair.program p xs len)
    (UInt64.ofNat xs.length) packed

def margin (p : Ptr) (xs : List SerializedAccSpec) := AccountView.dataPtr (accPtr p xs 7)

def selected (p len height : Ptr) (xs : List SerializedAccSpec) (packed : Bool) : SolanaM Unit := do
  headers p len xs
  PlacementEntry.access height (UInt64.ofNat xs.length) (margin p xs) packed
  commit p len xs packed

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem few (small : xs.length < 10) (height : Ptr) :
    run p height s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 10) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr small
  rw [PlacementEntry.run,bind (num wire),decide_eq_false no]
  rfl

theorem route (many : 10 ≤ xs.length) (height : Ptr) :
    run p height s = body p len height xs s := by
  have yes : UInt64.ofNat xs.length ≥ 10 := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire];exact many
  have enough : SolanaM.require (decide (UInt64.ofNat xs.length ≥ 10)) Err.notEnoughAccountKeys s =
      .ok () s := by rw [decide_eq_true yes];rfl
  rw [PlacementEntry.run,bind (num wire),bind enough,bind (ConstructiveCpiFwd.parse9_valid wire (by omega))]
  dsimp only
  rw [bind (wire.nextCursor_at (k:=8) (by omega)),bind (wire.nextCursor_at (k:=9) (by omega))]
  rfl

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 10 ≤ xs.length)
    (fmt : Format (BankWire.message s p xs len) packed) (height : Ptr) :
    run p height s = selected p len height xs packed s := by
  have im := (BankLayout.instruction wire low).2.1
  have size : len.toNat = (BankWire.message s p xs len).length := by rw [BankWire.message,BankWire.length]
  have full := PlaceShape.fits fmt
  have tag : s.readU64 (OwnerPair.message p xs) = PlaceWire.tag packed := by
    apply (AccountImage.tagEq im (by omega) _).mpr
    exact fmt.1.trans (PlaceShape.encoded _).symm
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok (PlaceWire.tag packed) s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,tag]
  have flag : (PlaceWire.tag packed == PlaceWire.tag true) = packed := by cases packed <;> decide
  have enough : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s := by
    rw [require_ok_iff];exact ⟨decide_eq_true (UInt64.le_iff_toNat_le.mpr (by change 8 ≤ len.toNat;omega)),rfl⟩
  have decoded := (PlaceDecode.complete im size).mpr ⟨fmt,rfl,rfl⟩
  rw [route wire many,body,request,bind enough,bind read,flag,bind decoded]
  rfl

end Program.PlacementRoute
