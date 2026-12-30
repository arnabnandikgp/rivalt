import ProducerRequests
import FirmEnrollFront

namespace Program.ProducerRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}

abbrev gov (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 0
abbrev payer (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 1
abbrev cfg (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 2
abbrev dom (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 3
abbrev margin (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 4
abbrev reg (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 5
abbrev producer (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 6
abbrev code (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 7
abbrev system (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 8
abbrev program := OwnerPair.program
abbrev ix := OwnerPair.message

def gate (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  ProducerEnroll.originals (gov p xs) (payer p xs) (cfg p xs) (dom p xs) (margin p xs) (reg p xs) (system p xs)
  requireSigner (gov p xs)
  requireSigner (payer p xs)
  requireWritable (payer p xs) Err.missingRequiredSignature
  FirmPublish.header (cfg p xs) (program p xs len) 42 0x288348732b65272d
  FirmPublish.header (dom p xs) (program p xs len) 82 0x1b7329923fe7bfa7

abbrev openMargin (p len : Ptr) (xs : List SerializedAccSpec) :=
  ProducerEnroll.newMargin (payer p xs) (margin p xs) (system p xs) (program p xs len) (ix p xs)

abbrev openReg (p len : Ptr) (xs : List SerializedAccSpec) :=
  ProducerEnroll.newRegistration (payer p xs) (reg p xs) (system p xs) (program p xs len) (ix p xs)

def late (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  FirmEnroll.protocol (gov p xs) (cfg p xs) (program p xs len)
  ProducerEnroll.domain (dom p xs) (program p xs len)
  SolanaM.require (len >= 44) Err.invalidInstructionData
  SolanaM.require (UInt64.ofNat xs.length == 9) 6000
  requireNonDup (producer p xs) 6014
  requireNonDup (code p xs) 6014
  ProducerCode.verify (producer p xs) (code p xs) (ix p xs+12)

abbrev finish (p : Ptr) (xs : List SerializedAccSpec) :=
  ProducerWrites.save (dom p xs) (payer p xs) (margin p xs) (reg p xs)
    (producer p xs) (code p xs) (ix p xs)

def run (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  gate p len xs
  let a ← openMargin p len xs
  let b ← openReg p len xs
  late p len xs
  finish p xs a b

def Select (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  12 ≤ len.toNat ∧ (message s p xs len).take 8 = ProducerRegistration.selector

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 9) :
    ProducerEnroll.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 9) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr few
  have parse : Input.parse9 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse9,MakerClock.bind (num wire),decide_eq_false no]
    rfl
  rw [ProducerEnroll.entry,MakerClock.bind (num wire)]
  simp only [Bind.bind,SolanaM.bind,parse]

theorem route (many : 9 ≤ xs.length) :
    ProducerEnroll.entry p s = (do
      SolanaM.require (len >= 12) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x0be1211fea38fd94)
      run p len xs : SolanaM Unit) s := by
  rw [ProducerEnroll.entry,MakerClock.bind (num wire),
    MakerClock.bind (ConstructiveCpiFwd.parse9_valid wire many)]
  simp only [run,gate,late,finish,ProducerWrites.save,GovernRole.assoc]

theorem select (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (width : 12 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = 0x0be1211fea38fd94 ↔
      (message s p xs len).take 8 = ProducerRegistration.selector := by
  have im := (BankLayout.instruction wire low).2.1
  exact AccountImage.tagEq im (by rw [message,BankWire.length];omega) _

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 9 ≤ xs.length)
    (valid : Select s p len xs) :
    ProducerEnroll.entry p s = (run p len xs) s := by
  have width : 12 ≤ len := UInt64.le_iff_toNat_le.mpr valid.1
  have tag := (select wire low valid.1).mpr valid.2
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok 0x0be1211fea38fd94 s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,tag]
  have accept : SolanaM.require (decide (len ≥ 12)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
  have ok : Owner.check ((0x0be1211fea38fd94:Ptr) == 0x0be1211fea38fd94) s = .ok () s := rfl
  rw [route wire many,MakerClock.bind accept,MakerClock.bind read,MakerClock.bind ok]

theorem wrong (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 9 ≤ xs.length)
    (bad : ¬Select s p len xs) : ∃ c, ProducerEnroll.entry p s = .err c s := by
  rw [route wire many]
  by_cases width : len ≥ 12
  · have fit : 12 ≤ len.toNat := UInt64.le_iff_toNat_le.mp width
    have no : s.readU64 (OwnerPair.message p xs) ≠ 0x0be1211fea38fd94 :=
      fun eq => bad ⟨fit,(select wire low fit).mp eq⟩
    refine ⟨Err.invalidAccountData,?_⟩
    simp only [Bind.bind,SolanaM.bind,decide_eq_true width,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr no,Owner.check]
    rfl
  rw [decide_eq_false width]
  exact ⟨Err.invalidInstructionData,rfl⟩

end Program.ProducerRoute
