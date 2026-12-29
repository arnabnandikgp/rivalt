import MakerAccess
import BankAlias

namespace Program.MakerRoute
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerGuard BankWire

abbrev gate (p len : Ptr) (xs : List SerializedAccSpec) :=
  prepare (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (OwnerPair.program p xs len) len (UInt64.ofNat xs.length)
abbrev update (p : Ptr) (xs : List SerializedAccSpec) :=
  MakerPublish.update (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (OwnerPair.message p xs)
def Select (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  8 ≤ len.toNat ∧ (message s p xs len).take 8 = selector

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem countEq : (UInt64.ofNat xs.length).toNat = xs.length := by
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt wire.lenLt64]

theorem num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
  simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]

theorem small (few : xs.length < 3) :
    MakerPublish.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 3) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr few
  rw [MakerPublish.entry,MakerClock.bind (num wire),decide_eq_false no]
  rfl

theorem enough (many : 3 ≤ xs.length) :
    SolanaM.require (decide (UInt64.ofNat xs.length ≥ 3)) Err.notEnoughAccountKeys s =
      .ok () s := by
  apply (require_ok_iff ..).mpr
  rw [decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
  exact ⟨many,rfl⟩

theorem route (many : 3 ≤ xs.length) :
    MakerPublish.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x05dbe0b8a0b6b181)
      gate p len xs
      update p xs : SolanaM Unit) s := by
  rw [MakerPublish.entry,MakerClock.bind (num wire),MakerClock.bind (enough wire many),
    MakerClock.bind (wire.parse3_valid many)]
  simp only [gate,prepare,GovernRole.assoc]

theorem select (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (width : 8 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = 0x05dbe0b8a0b6b181 ↔
      (message s p xs len).take 8 = selector := by
  have im := (BankLayout.instruction wire low).2.1
  exact AccountImage.tagEq im (by rw [message,length];exact width) _

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 3 ≤ xs.length)
    (valid : Select s p len xs) :
    MakerPublish.entry p s = (gate p len xs >>= fun _ => update p xs) s := by
  have width : 8 ≤ len := UInt64.le_iff_toNat_le.mpr valid.1
  have tag := (select wire low valid.1).mpr valid.2
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok 0x05dbe0b8a0b6b181 s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,tag]
  have accept : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
  have ok : Owner.check ((0x05dbe0b8a0b6b181:Ptr) == 0x05dbe0b8a0b6b181) s = .ok () s := rfl
  rw [route wire many,MakerClock.bind accept,MakerClock.bind read,MakerClock.bind ok]

theorem wrong (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 3 ≤ xs.length)
    (bad : ¬Select s p len xs) : ∃ c, MakerPublish.entry p s = .err c s := by
  rw [route wire many]
  by_cases width : len ≥ 8
  · have fit : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp width
    have no : s.readU64 (OwnerPair.message p xs) ≠ 0x05dbe0b8a0b6b181 :=
      fun eq => bad ⟨fit,(select wire low fit).mp eq⟩
    refine ⟨Err.invalidAccountData,?_⟩
    simp only [Bind.bind,SolanaM.bind,decide_eq_true width,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr no,Owner.check]
    rfl
  rw [decide_eq_false width]
  exact ⟨Err.invalidInstructionData,rfl⟩

end Program.MakerRoute
