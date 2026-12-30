import LaneControl
import LaneControlEffects
import FirmEnrollRoute

namespace Program.LaneControlRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open MakerRoute (countEq num)
open LaneControlWire (selector)
variable {s t u v post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}

abbrev owner (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 0
abbrev reg (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 1
abbrev lane (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 2
abbrev ctrl (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 3
abbrev producer (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 4
abbrev code (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 5
abbrev book (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 6
abbrev program := OwnerPair.program
abbrev ix := OwnerPair.message

def gate (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  requireNonDup (owner p xs) 2040
  requireSigner (owner p xs)
  FirmPublish.headers (reg p xs) (lane p xs) (program p xs len)
  requireWritable (lane p xs) 2000
  requireNonDup (ctrl p xs) Err.invalidSeeds
  requireNonDup (book p xs) 2040
  requireWritable (book p xs) 2000

def identify (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  FirmPublish.registration (owner p xs) (reg p xs) (program p xs len)
  LaneStartAccess.linked (reg p xs) (producer p xs) (code p xs)
  FirmPublish.lane (reg p xs) (lane p xs) (program p xs len)
  requireKeyEq (AccountView.dataPtr (lane p xs)+78) (AccountView.keyPtr (book p xs)) 2001

def signer (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Ptr := do
  let seeds ← stackAlloc 160
  LaneControl.find (ctrl p xs) (lane p xs) (program p xs len) seeds
  return seeds

def ready (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  SolanaM.require (len >= 493) Err.invalidInstructionData
  SolanaM.require (UInt64.ofNat xs.length == 7) 6000
  ProducerCode.verify (producer p xs) (code p xs) (AccountView.dataPtr (reg p xs)+174)
  LaneControl.prepare (lane p xs) (ix p xs)

def send (p : Ptr) (xs : List SerializedAccSpec) (seeds : Ptr) : SolanaM Unit := do
  let msg ← stackAlloc 488
  LaneControl.payload (ix p xs) msg
  LaneControl.invoke (owner p xs) (ctrl p xs) (book p xs) (producer p xs) seeds msg

def verify (p : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  LaneControl.publication (reg p xs) (lane p xs) (book p xs)
  LaneControl.terms (book p xs) (ix p xs)

def run (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  gate p len xs
  identify p len xs
  let seeds ← signer p len xs
  ready p len xs
  send p xs seeds
  verify p xs
  LaneControl.advance (lane p xs)

def Select (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  8 ≤ len.toNat ∧ (message s p xs len).take 8 = selector

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 7) :
    LaneControl.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 7) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr few
  rw [LaneControl.entry,MakerClock.bind (num wire),decide_eq_false no]
  rfl

theorem route (many : 7 ≤ xs.length) :
    LaneControl.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x392b05f56d13d29c)
      run p len xs : SolanaM Unit) s := by
  have enough : SolanaM.require (decide (UInt64.ofNat xs.length ≥ 7)) Err.notEnoughAccountKeys s =
      .ok () s := by
    apply (require_ok_iff ..).mpr
    rw [decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact ⟨many,rfl⟩
  rw [LaneControl.entry,MakerClock.bind (num wire),MakerClock.bind enough,
    MakerClock.bind (wire.parse7_valid many)]
  simp only [run,gate,identify,signer,ready,send,verify,GovernRole.assoc,CreateInvoke.pureBind]

theorem select (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (width : 8 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = 0x392b05f56d13d29c ↔
      (message s p xs len).take 8 = selector := by
  have im := (BankLayout.instruction wire low).2.1
  exact AccountImage.tagEq im (by rw [message,BankWire.length];exact width) _

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 7 ≤ xs.length)
    (valid : Select s p len xs) :
    LaneControl.entry p s = (run p len xs) s := by
  have width : 8 ≤ len := UInt64.le_iff_toNat_le.mpr valid.1
  have tag := (select wire low valid.1).mpr valid.2
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok 0x392b05f56d13d29c s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,tag]
  have accept : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
  have ok : Owner.check ((0x392b05f56d13d29c:Ptr) == 0x392b05f56d13d29c) s = .ok () s := rfl
  rw [route wire many,MakerClock.bind accept,MakerClock.bind read,MakerClock.bind ok]

theorem wrong (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 7 ≤ xs.length)
    (bad : ¬Select s p len xs) : ∃ c, LaneControl.entry p s = .err c s := by
  rw [route wire many]
  by_cases width : len ≥ 8
  · have fit : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp width
    have no : s.readU64 (OwnerPair.message p xs) ≠ 0x392b05f56d13d29c :=
      fun eq => bad ⟨fit,(select wire low fit).mp eq⟩
    refine ⟨Err.invalidAccountData,?_⟩
    simp only [Bind.bind,SolanaM.bind,decide_eq_true width,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr no,Owner.check]
    rfl
  rw [decide_eq_false width]
  exact ⟨Err.invalidInstructionData,rfl⟩

end Program.LaneControlRoute
