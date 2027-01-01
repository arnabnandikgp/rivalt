import PackedStored

namespace Program.PackedRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedPlan (selected selector)
open CollectSequence (bind refused)
open OwnerPair (program)
open BankWire (message)
open StartInput (Input)
open PackedInput (many)
variable {s : SvmState} {p height : Ptr} {k : Key} {xs : List SerializedAccSpec} {len : Ptr}
    {h : Ptr}

abbrev alloc (p len : Ptr) (xs : List SerializedAccSpec) (height : Ptr) :=
  PackedEffect.body (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
    (accPtr p xs 4) (program p xs len) (OwnerPair.message p xs) (UInt64.ofNat xs.length) height

abbrev headers (p len : Ptr) (xs : List SerializedAccSpec) :=
  PackedStart.headers (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
    (accPtr p xs 4) (program p xs len)

def call (p len : Ptr) (xs : List SerializedAccSpec) (height : Ptr) : SolanaM Unit := do
  headers p len xs
  alloc p len xs height

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 5) :
    PackedStart.run p h s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 5) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq wire]
    exact Nat.not_le.mpr few
  have stop : Input.parse5 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse5,bind (MakerRoute.num wire),decide_eq_false no];rfl
  rw [PackedStart.run,bind (MakerRoute.num wire),refused stop]

theorem route (many : 5 ≤ xs.length) :
    PackedStart.run p h s = (do
      SolanaM.require (len >= 9) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0xbf599cb12ce03ee3)
      call p len xs h : SolanaM Unit) s := by
  rw [PackedStart.run,bind (MakerRoute.num wire),bind (wire.parse5_valid many)]
  simp only [call,alloc,PackedEffect.body,PackedGrant.check,PackedParents.parents,PackedParents.mode,
    PackedGrant.authorize,GovernRole.assoc]
  rfl

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 5 ≤ xs.length) :
    PackedStart.run p h s = if selected (message s p xs len) then call p len xs h s
      else if len ≥ 9 then .err Err.invalidAccountData s else .err Err.invalidInstructionData s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  rw [route wire many]
  by_cases room : len ≥ 9
  · have width : 9 ≤ (message s p xs len).length := size ▸ UInt64.le_iff_toNat_le.mp room
    have sig : s.readU64 (OwnerPair.message p xs) = 0xbf599cb12ce03ee3 ↔
        (message s p xs len).take 8 = selector :=
      AccountImage.tagEq (BankLayout.instruction wire low).2.1 (by omega) 0xbf599cb12ce03ee3
    have load : loadU64 (OwnerPair.message p xs) 0 s = .ok (s.readU64 (OwnerPair.message p xs)) s := by
      simp only [loadU64,UInt64.add_zero];rfl
    have yes : SolanaM.require (decide (len ≥ 9)) Err.invalidInstructionData s = .ok () s :=
      (require_ok_iff ..).mpr ⟨decide_eq_true room,rfl⟩
    rw [bind yes,bind load,ite_eq_left room]
    by_cases good : selected (message s p xs len)
    · rw [ite_eq_left good,sig.mpr good.2];rfl
    · have no := mt sig.mp (fun k => good ⟨width,k⟩)
      rw [ite_eq_right good,beq_eq_false_iff_ne.mpr no];rfl
  · have no : ¬selected (message s p xs len) :=
      fun k => room (UInt64.le_iff_toNat_le.mpr (size ▸ k.1))
    rw [ite_eq_right no,ite_eq_right room,decide_eq_false room];rfl

end Program.PackedRoute
