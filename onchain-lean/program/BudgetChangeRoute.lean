import BudgetChangeRule
import BudgetChangeAuthority

namespace Program.BudgetChangeRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BudgetChangeRule (selected selector)
open CollectSequence (bind refused)
open BankWire (message)
open OwnerPair (program)
variable {s : SvmState} {p : Ptr} {len : Ptr} {xs : List SerializedAccSpec}

open BudgetChangeHeader (inspect slots)
open BudgetChangeAuthority (run)

def body (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  run (slots p len xs)
  BudgetChange.finish (accPtr p xs 3) (OwnerPair.message p xs) len (UInt64.ofNat xs.length)

def call (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  inspect (slots p len xs)
  body p len xs

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 4) :
    BudgetChange.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 4) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq wire]
    exact Nat.not_le.mpr few
  have stop : Input.parse4 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse4,bind (MakerRoute.num wire),decide_eq_false no];rfl
  rw [BudgetChange.entry,bind (MakerRoute.num wire),refused stop]

theorem route (many : 4 ≤ xs.length) :
    BudgetChange.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      SolanaM.require ((← loadU64 (OwnerPair.message p xs) 0) == 0xeb209f93c9b7eeeb) Err.invalidInstructionData
      call p len xs : SolanaM Unit) s := by
  rw [BudgetChange.entry,bind (MakerRoute.num wire),bind (wire.parse4_valid many)]
  rfl

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 4 ≤ xs.length) :
    BudgetChange.entry p s = if selected (message s p xs len) then call p len xs s
      else .err Err.invalidInstructionData s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  rw [route wire many]
  by_cases room : len ≥ 8
  · have width : 8 ≤ (message s p xs len).length := size ▸ UInt64.le_iff_toNat_le.mp room
    have sig : s.readU64 (OwnerPair.message p xs) = 0xeb209f93c9b7eeeb ↔
        (message s p xs len).take 8 = selector :=
      AccountImage.tagEq (BankLayout.instruction wire low).2.1 (by omega) 0xeb209f93c9b7eeeb
    have load : loadU64 (OwnerPair.message p xs) 0 s = .ok (s.readU64 (OwnerPair.message p xs)) s := by
      simp only [loadU64,UInt64.add_zero];rfl
    have yes : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
      (require_ok_iff ..).mpr ⟨decide_eq_true room,rfl⟩
    rw [bind yes,bind load]
    by_cases good : selected (message s p xs len)
    · rw [ite_eq_left good,sig.mpr good.2];rfl
    · have no := mt sig.mp (fun k => good ⟨width,k⟩)
      rw [ite_eq_right good,beq_eq_false_iff_ne.mpr no];rfl
  · have no : ¬selected (message s p xs len) :=
      fun k => room (UInt64.le_iff_toNat_le.mpr (size ▸ k.1))
    rw [ite_eq_right no,decide_eq_false room];rfl

end Program.BudgetChangeRoute
