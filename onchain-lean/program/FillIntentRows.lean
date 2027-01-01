import FillIntent
import RouteAccepted
import RestingRows

namespace Program.FillIntentRows
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FillIntent (span candidates)
open PlaceShape (bit)
open CollectSequence (bind)
variable {s t : SvmState} {p len n : Ptr} {msg : Bytes}
variable {explicit : Bool}

def count (msg : Bytes) := Wire.read msg 112 4
def Shape (msg : Bytes) := 116 + count msg * 44 ≤ msg.length ∧ bit msg 39 ≤ 1

theorem space (k : UInt32) :
    (116+k.toUInt64*44).toNat = 116+k.toNat*44 := by
  have bound := k.toNat_lt
  have mul : (k.toUInt64*44).toNat = k.toNat*44 := by
    rw [UInt64.toNat_mul,UInt32.toNat_toUInt64]
    change k.toNat*44%2^64 = _
    exact Nat.mod_eq_of_lt (by omega)
  rw [u64_add_toNat_noWrap (by rw [mul];change 116+_ < _;omega),mul]
  rfl

variable (im : BytesAt s p msg)
include im

theorem decoded (size : len.toNat = msg.length) :
    span p len s = .ok n t ↔ Shape msg ∧ n.toNat = count msg ∧ t = s := by
  by_cases hi : 116 ≤ msg.length
  · have width : (116:Ptr) ≤ len := UInt64.le_iff_toNat_le.mpr (by rw [size];exact hi)
    have side : s.readU8 (p+39) = bit msg 39 := PlaceShape.byteAt im 39 (by omega)
    have rows : (s.readU32 (p+112)).toNat = count msg := read32 im 112 hi
    have valid : SolanaM.require (116 <= len) Err.invalidInstructionData s = .ok () s := by
      simp [SolanaM.require,width,SolanaM.pure]
    rw [span,bind valid,bind (RouteRule.byteLoad ..),bind (RouteRule.intLoad ..)]
    simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,Bool.and_eq_true,
      decide_eq_true_eq,pure_ok_iff,UInt64.le_iff_toNat_le,space,side,rows,size,
      ← UInt64.toNat_inj,UInt32.toNat_toUInt64,Shape]
    constructor
    · rintro ⟨_,⟨⟨ok,room⟩,rfl⟩,eq,rfl⟩
      exact ⟨⟨room,ok⟩,eq,rfl⟩
    · rintro ⟨⟨room,ok⟩,eq,rfl⟩
      exact ⟨_,⟨⟨ok,room⟩,rfl⟩,eq,rfl⟩
  · have small : ¬ (116:Ptr) ≤ len := by rw [UInt64.le_iff_toNat_le,size];exact hi
    have no : ¬Shape msg := fun h => hi (Nat.le_trans (Nat.le_add_right ..) h.1)
    have stop : SolanaM.require (116 <= len) Err.invalidInstructionData s = .err Err.invalidInstructionData s := by
      simp [SolanaM.require,small,SolanaM.fail]
    rw [span,CollectSequence.refused stop]
    simp [no]

theorem checked (fmt : Shape msg) (num : n.toNat = count msg) :
    candidates p n explicit s = .ok () t ↔
    RestingRows.Valid msg 116 (PlaceTerms.word msg 40) explicit (count msg) ∧ t = s := by
  have enough := fmt.1
  have amount : s.readU64 (p+40) = PlaceTerms.word msg 40 := PlaceTerms.atWord im 40 (by omega)
  rw [candidates,bind (RouteRule.wordLoad ..),amount,← num]
  exact RestingRows.complete im (fun _ => by rw [num];exact enough)

end Program.FillIntentRows
