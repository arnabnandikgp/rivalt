import FirmReplaceBinding
import FirmEnroll
import MakerInitCalls

namespace Program.FirmEnrollRoute
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open MakerRoute (num countEq)

def front (g o q a b pid : Ptr) : SolanaM Unit := do
  requireSigner g
  requireSigner o
  requireWritable o Err.missingRequiredSignature
  FirmPublish.header q pid 42 0x288348732b65272d
  FirmPublish.headers a b pid

def fresh (o c y : Ptr) : SolanaM Unit := do
  requireNonDup o
  requireNonDup c
  requireNonDup y
  CPI.checkSystemProg y
  Owner.check (← AccountView.isExecutable y)
  requireKeyEq (AccountView.ownerPtr c) (AccountView.keyPtr y)
  Owner.check ((← AccountView.lamports c) == 0)
  Owner.check ((← AccountView.dataLen c) == 0)
  Owner.check (!(← AccountView.isExecutable c))

def seed (b : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU32 buf 145 0x6d726966
  Owner.seed buf 0 (buf+145) 4
  Owner.seed buf 16 (AccountView.keyPtr b) 32
  return buf

def pay (o b c y pid : Ptr) : SolanaM UInt8 := do
  fresh o c y
  let buf ← seed b
  let k ← MakerInit.derive c pid buf 2
  Create.invoke o c y pid 1750 buf
  return k

def init (o b c : Ptr) (k : UInt8) : SolanaM Unit := do
  Create.init c 0x682b5532f0d36bfc k
  memcpy (data c+10) (name b) 32
  memcpy (data c+42) (name o) 32

def after (g o q a b pid count : Ptr) : SolanaM Unit := do
  FirmEnroll.protocol g q pid
  FirmPermit.identity o a b pid
  SolanaM.require (count == 7) 6000

def update (b c ix len : Ptr) : SolanaM Unit := do
  FirmInstall.replace (data c) (ix+8) (len-8) 0 (← loadU64 (data b) 158)

abbrev gate (p len : Ptr) (xs : List SerializedAccSpec) :=
  front (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
    (accPtr p xs 4) (OwnerPair.program p xs len)

abbrev openBook (p len : Ptr) (xs : List SerializedAccSpec) :=
  pay (accPtr p xs 1) (accPtr p xs 4) (accPtr p xs 5) (accPtr p xs 6) (OwnerPair.program p xs len)

abbrev start (p : Ptr) (xs : List SerializedAccSpec) :=
  init (accPtr p xs 1) (accPtr p xs 4) (accPtr p xs 5)

abbrev verify (p len : Ptr) (xs : List SerializedAccSpec) :=
  after (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
    (accPtr p xs 4) (OwnerPair.program p xs len) (UInt64.ofNat xs.length)

abbrev write (p len : Ptr) (xs : List SerializedAccSpec) :=
  update (accPtr p xs 4) (accPtr p xs 5) (OwnerPair.message p xs) len

def run (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  gate p len xs
  let k ← openBook p len xs
  start p xs k
  verify p len xs
  write p len xs

def Select (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  8 ≤ len.toNat ∧ (message s p xs len).take 8 = FirmWriteRule.enrollTag

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 7) :
    FirmEnroll.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 7) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr few
  have parse : Input.parse7 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse7,MakerClock.bind (num wire),decide_eq_false no]
    rfl
  rw [FirmEnroll.entry,MakerClock.bind (num wire)]
  simp only [Bind.bind,SolanaM.bind,parse]

theorem route (many : 7 ≤ xs.length) :
    FirmEnroll.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x5e3eb70741725c83)
      run p len xs : SolanaM Unit) s := by
  rw [FirmEnroll.entry,MakerClock.bind (num wire),
    MakerClock.bind (wire.parse7_valid many)]
  simp only [run,front,pay,fresh,seed,init,after,update,FirmEnroll.allocate,FirmPermit.identity,GovernRole.assoc,CreateInvoke.pureBind]

theorem select (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (width : 8 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = 0x5e3eb70741725c83 ↔
      (message s p xs len).take 8 = FirmWriteRule.enrollTag := by
  have im := (BankLayout.instruction wire low).2.1
  exact AccountImage.tagEq im (by rw [message,BankWire.length];exact width) _

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 7 ≤ xs.length)
    (valid : Select s p len xs) :
    FirmEnroll.entry p s = (run p len xs) s := by
  have width : 8 ≤ len := UInt64.le_iff_toNat_le.mpr valid.1
  have tag := (select wire low valid.1).mpr valid.2
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok 0x5e3eb70741725c83 s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,tag]
  have accept : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
  have ok : Owner.check ((0x5e3eb70741725c83:Ptr) == 0x5e3eb70741725c83) s = .ok () s := rfl
  rw [route wire many,MakerClock.bind accept,MakerClock.bind read,MakerClock.bind ok]

theorem wrong (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 7 ≤ xs.length)
    (bad : ¬Select s p len xs) : ∃ c, FirmEnroll.entry p s = .err c s := by
  rw [route wire many]
  by_cases width : len ≥ 8
  · have fit : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp width
    have no : s.readU64 (OwnerPair.message p xs) ≠ 0x5e3eb70741725c83 :=
      fun eq => bad ⟨fit,(select wire low fit).mp eq⟩
    refine ⟨Err.invalidAccountData,?_⟩
    simp only [Bind.bind,SolanaM.bind,decide_eq_true width,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr no,Owner.check]
    rfl
  rw [decide_eq_false width]
  exact ⟨Err.invalidInstructionData,rfl⟩

end Program.FirmEnrollRoute
