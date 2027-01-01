import JournalOpenStored

namespace Program.JournalOpenRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CollectSequence (bind refused)
open BankWire (message)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}

variable {count : Ptr}
open JournalOpenEffect (body)

def call (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  let q := slots p len xs
  JournalOpenHeader.check q
  body q len (UInt64.ofNat xs.length)

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 7) :
    JournalOpen.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 7) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq wire]
    exact Nat.not_le.mpr few
  have stop : Input.parse7 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse7,bind (MakerRoute.num wire),decide_eq_false no];rfl
  rw [JournalOpen.entry,bind (MakerRoute.num wire),refused stop]

theorem route (many : 7 ≤ xs.length) :
    JournalOpen.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      SolanaM.require ((← loadU64 (OwnerPair.message p xs) 0) == 0xf5661f66b83c8bf5) Err.invalidInstructionData
      call p len xs : SolanaM Unit) s := by
  rw [JournalOpen.entry,bind (MakerRoute.num wire),bind (wire.parse7_valid many)]
  rfl

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 7 ≤ xs.length) :
    JournalOpen.entry p s = if selected (message s p xs len) then call p len xs s
      else .err Err.invalidInstructionData s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  rw [route wire many]
  by_cases room : len ≥ 8
  · have width : 8 ≤ (message s p xs len).length := size ▸ UInt64.le_iff_toNat_le.mp room
    have sig : s.readU64 (OwnerPair.message p xs) = 0xf5661f66b83c8bf5 ↔
        (message s p xs len).take 8 = selector :=
      AccountImage.tagEq (BankLayout.instruction wire low).2.1 (by omega) 0xf5661f66b83c8bf5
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

end Program.JournalOpenRoute
