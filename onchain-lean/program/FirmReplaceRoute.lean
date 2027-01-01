import FirmPermit

namespace Program.FirmReplaceRoute
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open BankWire
open MakerRoute (num countEq)

def links (o b c : Ptr) : SolanaM Unit := do
  requireKeyEq (data c+10) (name b) 2001
  requireKeyEq (data c+42) (name o) 2001

def prepare (o a b c pid len count : Ptr) : SolanaM Unit := do
  requireSigner o
  FirmPublish.headers a b pid
  FirmPermit.identity o a b pid
  FirmChange.publication c pid
  links o b c
  SolanaM.require (len >= 16) Err.invalidInstructionData
  SolanaM.require (count == 4) 6000

abbrev gate (p len : Ptr) (xs : List SerializedAccSpec) :=
  prepare (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
    (OwnerPair.program p xs len) len (UInt64.ofNat xs.length)

abbrev update (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  let arg := OwnerPair.message p xs
  FirmInstall.replace (data (accPtr p xs 3)) (arg+16) (len-16) (← loadU64 arg 8)
    (← loadU64 (data (accPtr p xs 2)) 158)

def Select (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  8 ≤ len.toNat ∧ (message s p xs len).take 8 = FirmWriteRule.publishTag

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 4) :
    FirmPublish.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 4) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr few
  have parse : Input.parse4 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse4,MakerClock.bind (num wire),decide_eq_false no]
    rfl
  rw [FirmPublish.entry,MakerClock.bind (num wire)]
  simp only [Bind.bind,SolanaM.bind,parse]

theorem route (many : 4 ≤ xs.length) :
    FirmPublish.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x79b3081d28354bb4)
      gate p len xs
      update p len xs : SolanaM Unit) s := by
  rw [FirmPublish.entry,MakerClock.bind (num wire),
    MakerClock.bind (wire.parse4_valid many)]
  simp only [gate,prepare,update,links,FirmPublish.prepare,FirmPermit.identity,GovernRole.assoc]

theorem select (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (width : 8 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = 0x79b3081d28354bb4 ↔
      (message s p xs len).take 8 = FirmWriteRule.publishTag := by
  have im := (BankLayout.instruction wire low).2.1
  exact AccountImage.tagEq im (by rw [message,length];exact width) _

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 4 ≤ xs.length)
    (valid : Select s p len xs) :
    FirmPublish.entry p s = (gate p len xs >>= fun _ => update p len xs) s := by
  have width : 8 ≤ len := UInt64.le_iff_toNat_le.mpr valid.1
  have tag := (select wire low valid.1).mpr valid.2
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok 0x79b3081d28354bb4 s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,tag]
  have accept : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
  have ok : Owner.check ((0x79b3081d28354bb4:Ptr) == 0x79b3081d28354bb4) s = .ok () s := rfl
  rw [route wire many,MakerClock.bind accept,MakerClock.bind read,MakerClock.bind ok]

theorem wrong (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 4 ≤ xs.length)
    (bad : ¬Select s p len xs) : ∃ c, FirmPublish.entry p s = .err c s := by
  rw [route wire many]
  by_cases width : len ≥ 8
  · have fit : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp width
    have no : s.readU64 (OwnerPair.message p xs) ≠ 0x79b3081d28354bb4 :=
      fun eq => bad ⟨fit,(select wire low fit).mp eq⟩
    refine ⟨Err.invalidAccountData,?_⟩
    simp only [Bind.bind,SolanaM.bind,decide_eq_true width,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr no,Owner.check]
    rfl
  rw [decide_eq_false width]
  exact ⟨Err.invalidInstructionData,rfl⟩

end Program.FirmReplaceRoute
