import LaneStartPublication
import FirmEnrollFront

namespace Program.LaneStartRoute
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
abbrev reg (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 3
abbrev margin (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 4
abbrev market (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 5
abbrev budget (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 6
abbrev position (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 7
abbrev lane (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 8
abbrev producer (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 9
abbrev code (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 10
abbrev book (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 11
abbrev price (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 12
abbrev system (p : Ptr) (xs : List SerializedAccSpec) := accPtr p xs 13
abbrev program := OwnerPair.program
abbrev ix := OwnerPair.message

def gate (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  LaneStart.headers (gov p xs) (payer p xs) (cfg p xs) (reg p xs) (margin p xs)
    (market p xs) (budget p xs) (program p xs len)
  requireNonDup (position p xs) 2040
  requireNonDup (lane p xs) 2040
  requireNonDup (system p xs) 2007

abbrev openPos (p len : Ptr) (xs : List SerializedAccSpec) :=
  LaneStartAccess.newPosition (payer p xs) (position p xs) (system p xs)
    (program p xs len) (margin p xs) (market p xs)

abbrev openLane (p len : Ptr) (xs : List SerializedAccSpec) :=
  LaneStartAccess.newLane (payer p xs) (lane p xs) (system p xs)
    (program p xs len) (reg p xs) (market p xs)

def late (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  FirmEnroll.protocol (gov p xs) (cfg p xs) (program p xs len)
  LaneStartAccess.linked (reg p xs) (producer p xs) (code p xs)
  LaneStartAccess.identities (payer p xs) (reg p xs) (margin p xs)
    (market p xs) (budget p xs) (program p xs len)
  SolanaM.require (len >= 24) Err.invalidInstructionData
  SolanaM.require (UInt64.ofNat xs.length == 14) 6000
  ProducerCode.verify (producer p xs) (code p xs) (AccountView.dataPtr (reg p xs)+174)

abbrev check (p : Ptr) (xs : List SerializedAccSpec) :=
  LaneStartPublication.check (reg p xs) (market p xs) (position p xs) (book p xs) (price p xs)

def save (p : Ptr) (xs : List SerializedAccSpec) (pb lb : UInt8) (amount lots : Ptr) : SolanaM Unit := do
  LaneStart.fund (margin p xs) (position p xs) amount
  LaneStart.positionData (margin p xs) (market p xs) (position p xs) pb
  LaneStart.laneData (reg p xs) (position p xs) (lane p xs) (book p xs) (price p xs) lots lb
  LaneStartEvents.finish (AccountView.dataPtr (budget p xs)) (margin p xs) (lane p xs)
    (position p xs) amount

def complete (p : Ptr) (xs : List SerializedAccSpec) (pb lb : UInt8) : SolanaM Unit := do
  let lots ← loadU64 (ix p xs) 16
  LaneStart.assign (AccountView.dataPtr (budget p xs)) lots
  check p xs
  let amount ← loadU64 (ix p xs) 8
  save p xs pb lb amount lots

def run (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  gate p len xs
  let a ← openPos p len xs
  let b ← openLane p len xs
  late p len xs
  complete p xs a b

def Select (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  8 ≤ len.toNat ∧ (message s p xs len).take 8 = LaneStartWire.selector

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 14) :
    LaneStart.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 14) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr few
  rw [LaneStart.entry,MakerClock.bind (num wire),decide_eq_false no]
  rfl

theorem route (many : 14 ≤ xs.length) :
    LaneStart.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x89ebd5480fd886d5)
      run p len xs : SolanaM Unit) s := by
  have cnt : UInt64.ofNat xs.length ≥ 14 := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire];exact many
  have good : SolanaM.require (decide (UInt64.ofNat xs.length ≥ 14))
      Err.notEnoughAccountKeys s = .ok () s := (require_ok_iff ..).mpr ⟨decide_eq_true cnt,rfl⟩
  rw [LaneStart.entry,MakerClock.bind (num wire),MakerClock.bind good,
    MakerClock.bind (ConstructiveCpiFwd.parse9_valid wire (by omega))]
  dsimp only
  rw [MakerClock.bind (wire.nextCursor_at (k:=8) (by omega)),
    MakerClock.bind (wire.nextCursor_at (k:=9) (by omega)),
    MakerClock.bind (wire.nextCursor_at (k:=10) (by omega)),
    MakerClock.bind (wire.nextCursor_at (k:=11) (by omega)),
    MakerClock.bind (wire.nextCursor_at (k:=12) (by omega))]
  simp only [run,gate,late,complete,check,save,LaneStartPublication.check,
    LaneStartEvents.finish,GovernRole.assoc]

theorem select (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (width : 8 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = 0x89ebd5480fd886d5 ↔
      (message s p xs len).take 8 = LaneStartWire.selector := by
  have im := (BankLayout.instruction wire low).2.1
  exact AccountImage.tagEq im (by rw [message,BankWire.length];omega) _

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 14 ≤ xs.length)
    (valid : Select s p len xs) :
    LaneStart.entry p s = (run p len xs) s := by
  have width : 8 ≤ len := UInt64.le_iff_toNat_le.mpr valid.1
  have tag := (select wire low valid.1).mpr valid.2
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok 0x89ebd5480fd886d5 s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,tag]
  have accept : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
  have ok : Owner.check ((0x89ebd5480fd886d5:Ptr) == 0x89ebd5480fd886d5) s = .ok () s := rfl
  rw [route wire many,MakerClock.bind accept,MakerClock.bind read,MakerClock.bind ok]

theorem wrong (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 14 ≤ xs.length)
    (bad : ¬Select s p len xs) : ∃ c, LaneStart.entry p s = .err c s := by
  rw [route wire many]
  by_cases width : len ≥ 8
  · have fit : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp width
    have no : s.readU64 (OwnerPair.message p xs) ≠ 0x89ebd5480fd886d5 :=
      fun eq => bad ⟨fit,(select wire low fit).mp eq⟩
    refine ⟨Err.invalidAccountData,?_⟩
    simp only [Bind.bind,SolanaM.bind,decide_eq_true width,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr no,Owner.check]
    rfl
  rw [decide_eq_false width]
  exact ⟨Err.invalidInstructionData,rfl⟩

end Program.LaneStartRoute
