import BackstopReleaseRule
import BackstopExitInput

namespace Program.BackstopReleaseRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}

open CollectSequence (bind refused)
open BankWire (message)

structure Slots where
  o : Ptr
  m : Ptr
  c : Ptr
  p : Ptr
  r : Ptr
  b : Ptr
  pid : Ptr

def slots (p len : Ptr) (xs : List SerializedAccSpec) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,
    accPtr p xs 5,OwnerPair.program p xs len⟩

def Slots.notice (q : Slots) : BackstopExitHeader.Slots := ⟨q.o,q.m,q.c,q.pid⟩

def check (q : Slots) := BackstopRelease.headers q.o q.m q.c q.p q.r q.b q.pid
def auth (q : Slots) := BackstopRelease.authorize q.o q.m q.c q.p q.r q.b q.pid

def release (q : Slots) (n : Ptr) : SolanaM Unit := do
  BackstopRelease.fraction q.m q.p q.b n q.pid
  BackstopRelease.finish q.m q.c q.p q.b

def prepare (q : Slots) (n : Ptr) : SolanaM Unit := do
  check q
  auth q
  SolanaM.require (n <= 64) 6011
  BackstopRelease.originals q.b n
  BackstopRelease.clock (dataPtr q.c) (dataPtr q.p)

def remaining (xs : List SerializedAccSpec) := UInt64.ofNat xs.length - 6

def call (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  prepare (slots p len xs) (remaining xs)
  release (slots p len xs) (remaining xs)

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 6) :
    BackstopRelease.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 6) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq wire]
    exact Nat.not_le.mpr few
  have stop : Input.parse6 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse6,bind (MakerRoute.num wire),decide_eq_false no];rfl
  rw [BackstopRelease.entry,bind (MakerRoute.num wire),refused stop]

theorem route (many : 6 ≤ xs.length) :
    BackstopRelease.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      SolanaM.require ((← loadU64 (OwnerPair.message p xs) 0) == 0x3aaf29e659f85744) Err.invalidInstructionData
      call p len xs : SolanaM Unit) s := by
  rw [BackstopRelease.entry,bind (MakerRoute.num wire),bind (wire.parse6_valid many)]
  simp only [call,prepare,release,GovernRole.assoc]
  rfl

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 6 ≤ xs.length) :
    BackstopRelease.entry p s = if selected (message s p xs len) then call p len xs s
      else .err Err.invalidInstructionData s := by
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  rw [route wire many]
  by_cases room : len ≥ 8
  · have width : 8 ≤ (message s p xs len).length := size ▸ UInt64.le_iff_toNat_le.mp room
    have sig : s.readU64 (OwnerPair.message p xs) = 0x3aaf29e659f85744 ↔
        (message s p xs len).take 8 = selector :=
      AccountImage.tagEq (BankLayout.instruction wire low).2.1 (by omega) 0x3aaf29e659f85744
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



end Program.BackstopReleaseRoute
