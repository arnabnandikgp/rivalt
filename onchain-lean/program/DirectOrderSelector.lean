import DirectOrder
import FillCheckRule

namespace Program.DirectOrderSelector
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open DirectOrder (route best menu unwind explicit known dispatch)
variable {s t : SvmState} {p len tag height : Ptr} {msg : Bytes}

def Policy (tag : Ptr) :=
  tag = best ∨ tag = menu ∨ tag = route ∨ tag = unwind

def Signed (msg : Bytes) (height tag : Ptr) :=
  8 ≤ msg.length ∧ tag = PlaceTerms.word msg 0 ∧ Policy tag ∧ height = 1

theorem valid : known tag = true ↔ Policy tag := by
  simp only [known,explicit,Policy,Bool.or_eq_true,beq_iff_eq,or_assoc]

theorem complete (im : BytesAt s p msg) (size : len.toNat = msg.length) :
    dispatch p len height s = .ok tag t ↔ Signed msg height tag ∧ t = s := by
  by_cases room : 8 ≤ msg.length
  · have wide : (8:Ptr) ≤ len := UInt64.le_iff_toNat_le.mpr (by rw [size];exact room)
    have init : SolanaM.require (8 <= len) Err.invalidInstructionData s = .ok () s :=
      by simp [SolanaM.require,wide,SolanaM.pure]
    have selector : s.readU64 (p+0) = PlaceTerms.word msg 0 := PlaceTerms.atWord im 0 room
    rw [dispatch,bind init,bind (RouteRule.wordLoad ..),selector]
    simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,valid,beq_iff_eq,pure_ok_iff,Signed]
    constructor
    · rintro ⟨_,⟨ok,rfl⟩,_,⟨top,rfl⟩,rfl,rfl⟩
      exact ⟨⟨room,rfl,ok,top⟩,rfl⟩
    · rintro ⟨⟨_,rfl,ok,top⟩,rfl⟩
      exact ⟨_,⟨ok,rfl⟩,_,⟨top,rfl⟩,rfl,rfl⟩
  · have small : ¬ (8:Ptr) ≤ len := by rw [UInt64.le_iff_toNat_le,size];exact room
    have stop : SolanaM.require (8 <= len) Err.invalidInstructionData s = .err Err.invalidInstructionData s :=
      by simp [SolanaM.require,small,SolanaM.fail]
    rw [dispatch,refused stop]
    simp [Signed,room]

theorem nested (im : BytesAt s p msg) (size : len.toNat = msg.length)
    (room : 8 ≤ msg.length) (ok : Policy (PlaceTerms.word msg 0)) (bad : height ≠ 1) :
    dispatch p len height s = .err 6025 s := by
  have wide : (8:Ptr) ≤ len := UInt64.le_iff_toNat_le.mpr (by rw [size];exact room)
  have selector : s.readU64 (p+0) = PlaceTerms.word msg 0 := PlaceTerms.atWord im 0 room
  rw [dispatch,bind (show SolanaM.require (8 <= len) Err.invalidInstructionData s = .ok () s
    by simp [SolanaM.require,wide,SolanaM.pure]),bind (RouteRule.wordLoad ..),selector,
    valid.mpr ok,beq_eq_false_iff_ne.mpr bad]
  rfl

end Program.DirectOrderSelector
