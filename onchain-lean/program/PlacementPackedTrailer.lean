import PlacementLegacyFind
import PlacementBranchStart

namespace Program.PlacementPackedTrailer
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlaceShape (revision)
open PackedBytes (atOffset)

def rev (msg : Bytes) := UInt64.ofNat (Wire.read msg (revision msg) 8)
def ident (msg : Bytes) := UInt64.ofNat (Wire.read msg (revision msg+8) 8)

theorem read {msg : Bytes} {a : Ptr} (im : BytesAt t a msg) (fmt : PlaceShape.Format msg true) :
    loadU64 (atOffset a (revision msg)) 0 t = .ok (rev msg) t ∧
    loadU64 (atOffset a (revision msg)) 8 t = .ok (ident msg) t := by
  have bound : revision msg+16 ≤ msg.length := fmt.2.2
  have x := read64 im (revision msg) (by omega)
  have y := read64 im (revision msg+8) (by omega)
  constructor
  · rw [rev,← x,UInt64.ofNat_toNat]
    apply (loadU64_ok_iff ..).mpr
    rw [UInt64.add_zero]
    exact ⟨rfl,rfl⟩
  · rw [ident,← y,UInt64.ofNat_toNat]
    apply (loadU64_ok_iff ..).mpr
    rw [PackedBytes.add]
    exact ⟨rfl,rfl⟩

theorem trailer (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (fr : Frame s t used) :
    loadU64 (endArgs s p xs len) 0 t = .ok (rev (BankWire.message s p xs len)) t ∧
    loadU64 (endArgs s p xs len) 8 t = .ok (ident (BankWire.message s p xs len)) t := by
  obtain ⟨hi,im,_⟩ := BankLayout.instruction h.bank.wire h.bank.low
  exact read (OwnerScratch.keepInput im hi (below fr)) ready.2.1.1

def seeds (ma : Raw) (id : Ptr) :=
  [Creation.seed "resting",Governance.asBytes ma.account.key,encode 8 id.toNat]

def answer (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  PlacementLegacyFind.answer (prepared t) (buffer t) (OwnerPair.program p xs len)
    (keyPtr (accPtr p xs 7)) (endArgs s p xs len + 8)

def Service (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Governance.Env) :=
  rev (BankWire.message s p xs len) = 0 →
    answer s t p xs len = e.derive (seeds (rows s p xs).ma (ident (BankWire.message s p xs len)))

end Program.PlacementPackedTrailer
