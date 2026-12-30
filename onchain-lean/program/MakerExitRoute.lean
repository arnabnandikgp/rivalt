import MakerExit
import MakerExitRequest
import MakerRoute

namespace Program.MakerExitRoute
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open BankWire
open MakerRoute (num countEq)

def prepare (o a b pid count : Ptr) : SolanaM Unit := do
  requireSigner o
  requireNonDup b 2040
  MakerExit.registration o a b pid
  MakerExit.margin o a b pid
  SolanaM.require (count == 3) 6000

abbrev gate (p len : Ptr) (xs : List SerializedAccSpec) :=
  prepare (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (OwnerPair.program p xs len) (UInt64.ofNat xs.length)
abbrev update (p : Ptr) (xs : List SerializedAccSpec) :=
  MakerExitWrite.close (data (accPtr p xs 1)) (data (accPtr p xs 2))
def Select (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  8 ≤ len.toNat ∧ (message s p xs len).take 8 = MakerExitRule.selector

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 3) :
    MakerExit.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 3) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr few
  have parse : Input.parse3 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse3,MakerClock.bind (num wire),decide_eq_false no]
    rfl
  rw [MakerExit.entry,MakerClock.bind (num wire)]
  simp only [Bind.bind,SolanaM.bind,parse]

theorem route (many : 3 ≤ xs.length) :
    MakerExit.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x5713bdd3dae2a020)
      gate p len xs
      update p xs : SolanaM Unit) s := by
  rw [MakerExit.entry,MakerClock.bind (num wire),
    MakerClock.bind (wire.parse3_valid many)]
  simp only [gate,prepare,GovernRole.assoc]

theorem select (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (width : 8 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = 0x5713bdd3dae2a020 ↔
      (message s p xs len).take 8 = MakerExitRule.selector := by
  have im := (BankLayout.instruction wire low).2.1
  exact AccountImage.tagEq im (by rw [message,length];exact width) _

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 3 ≤ xs.length)
    (valid : Select s p len xs) :
    MakerExit.entry p s = (gate p len xs >>= fun _ => update p xs) s := by
  have width : 8 ≤ len := UInt64.le_iff_toNat_le.mpr valid.1
  have tag := (select wire low valid.1).mpr valid.2
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok 0x5713bdd3dae2a020 s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,tag]
  have accept : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
  have ok : Owner.check ((0x5713bdd3dae2a020:Ptr) == 0x5713bdd3dae2a020) s = .ok () s := rfl
  rw [route wire many,MakerClock.bind accept,MakerClock.bind read,MakerClock.bind ok]

theorem wrong (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 3 ≤ xs.length)
    (bad : ¬Select s p len xs) : ∃ c, MakerExit.entry p s = .err c s := by
  rw [route wire many]
  by_cases width : len ≥ 8
  · have fit : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp width
    have no : s.readU64 (OwnerPair.message p xs) ≠ 0x5713bdd3dae2a020 :=
      fun eq => bad ⟨fit,(select wire low fit).mp eq⟩
    refine ⟨Err.invalidAccountData,?_⟩
    simp only [Bind.bind,SolanaM.bind,decide_eq_true width,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr no,Owner.check]
    rfl
  rw [decide_eq_false width]
  exact ⟨Err.invalidInstructionData,rfl⟩

end Program.MakerExitRoute
