import StartStored

namespace Program.StartRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open StartRule (selected selector)
open CollectSequence (bind refused)
open BankWire (message)
open OwnerPair (program)
open StartInput (Input many)
variable {s : SvmState} {p : Ptr} {k : Key} {len h : Ptr} {xs : List SerializedAccSpec}
    {height : Ptr}

abbrev alloc (p len : Ptr) (xs : List SerializedAccSpec) (height : Ptr) :=
  StartEffect.body (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
    (program p xs len) (OwnerPair.message p xs) (UInt64.ofNat xs.length) height

abbrev headers (p len : Ptr) (xs : List SerializedAccSpec) :=
  OrderStart.headers (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
    (program p xs len)

def call (p len : Ptr) (xs : List SerializedAccSpec) (height : Ptr) : SolanaM Unit := do
  headers p len xs
  alloc p len xs height

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 4) :
    OrderStart.run p h s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 4) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq wire]
    exact Nat.not_le.mpr few
  have stop : Input.parse4 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse4,bind (MakerRoute.num wire),decide_eq_false no];rfl
  rw [OrderStart.run,bind (MakerRoute.num wire),refused stop]

theorem route (many : 4 ≤ xs.length) :
    OrderStart.run p h s = (do
      SolanaM.require (len >= 16) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0xd2e9f78f79487bcd)
      call p len xs h : SolanaM Unit) s := by
  rw [OrderStart.run,bind (MakerRoute.num wire),bind (wire.parse4_valid many)]
  rfl

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 4 ≤ xs.length) :
    OrderStart.run p h s = if selected (message s p xs len) then call p len xs h s
      else if len ≥ 16 then .err Err.invalidAccountData s else .err Err.invalidInstructionData s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  rw [route wire many]
  by_cases room : len ≥ 16
  · have width : 16 ≤ (message s p xs len).length := size ▸ UInt64.le_iff_toNat_le.mp room
    have sig : s.readU64 (OwnerPair.message p xs) = 0xd2e9f78f79487bcd ↔
        (message s p xs len).take 8 = selector :=
      AccountImage.tagEq (BankLayout.instruction wire low).2.1 (by omega) 0xd2e9f78f79487bcd
    have load : loadU64 (OwnerPair.message p xs) 0 s = .ok (s.readU64 (OwnerPair.message p xs)) s := by
      simp only [loadU64,UInt64.add_zero];rfl
    have yes : SolanaM.require (decide (len ≥ 16)) Err.invalidInstructionData s = .ok () s :=
      (require_ok_iff ..).mpr ⟨decide_eq_true room,rfl⟩
    rw [bind yes,bind load,ite_eq_left room]
    by_cases good : selected (message s p xs len)
    · rw [ite_eq_left good,sig.mpr good.2];rfl
    · have no := mt sig.mp (fun k => good ⟨width,k⟩)
      rw [ite_eq_right good,beq_eq_false_iff_ne.mpr no];rfl
  · have no : ¬selected (message s p xs len) :=
      fun k => room (UInt64.le_iff_toNat_le.mpr (size ▸ k.1))
    rw [ite_eq_right no,ite_eq_right room,decide_eq_false room];rfl

end Program.StartRoute
