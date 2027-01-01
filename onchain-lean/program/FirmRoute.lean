import FirmGate

namespace Program.FirmRoute
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open BankWire
open MakerRoute (num countEq)

def Select (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (move : Bool) :=
  8 ≤ len.toNat ∧ (message s p xs len).take 8 = selector move

def code (move : Bool) : Ptr := if move then 0x0f9ddd0be2991629 else 0x6ba780151cd99aea

abbrev gate (p len : Ptr) (xs : List SerializedAccSpec) (move : Bool) :=
  FirmChange.prepare (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len) len
    (UInt64.ofNat xs.length) move

def apply (o b ix : Ptr) (move : Bool) : SolanaM Unit :=
  if move then FirmChange.reprice o b ix else FirmChange.revoke o b ix

abbrev update (p : Ptr) (xs : List SerializedAccSpec) (move : Bool) :=
  apply (name (accPtr p xs 0)) (data (accPtr p xs 1)) (OwnerPair.message p xs) move

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 2) :
    FirmChange.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 2) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr few
  have parse : Input.parse2 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse2,MakerClock.bind (num wire),decide_eq_false no]
    rfl
  rw [FirmChange.entry,MakerClock.bind (num wire)]
  simp only [Bind.bind,SolanaM.bind,parse]

theorem select (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (n : 8 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = code move ↔
      (message s p xs len).take 8 = selector move := by
  have im := (BankLayout.instruction wire low).2.1
  cases move <;> exact AccountImage.tagEq im (by rw [message,length];exact n) _

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 2 ≤ xs.length)
    (tag : Select s p len xs move) :
    FirmChange.entry p s = (gate p len xs move >>= fun _ => update p xs move) s := by
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok (code move) s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,(select wire low tag.1).mpr tag.2]
  have width : 8 ≤ len := UInt64.le_iff_toNat_le.mpr tag.1
  have accept : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
  have ok : SolanaM.require (code move == 0x0f9ddd0be2991629 || code move == 0x6ba780151cd99aea)
      Err.invalidInstructionData s = .ok () s := by cases move <;> rfl
  rw [FirmChange.entry,MakerClock.bind (num wire),MakerClock.bind (wire.parse2_valid many)]
  dsimp only
  rw [MakerClock.bind accept,MakerClock.bind read,MakerClock.bind ok]
  cases move <;> rfl

theorem unknown (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 2 ≤ xs.length)
    (bad : ∀ m, ¬Select s p len xs m) :
    FirmChange.entry p s = .err Err.invalidInstructionData s := by
  rw [FirmChange.entry,MakerClock.bind (num wire),MakerClock.bind (wire.parse2_valid many)]
  dsimp only
  by_cases wide : len ≥ 8
  · have size : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
    have no (m : Bool) : s.readU64 (OwnerPair.message p xs) ≠ code m :=
      fun eq => bad m ⟨size,(select wire low size).mp eq⟩
    have rev : s.readU64 (OwnerPair.message p xs) ≠ 0x6ba780151cd99aea := no false
    have price : s.readU64 (OwnerPair.message p xs) ≠ 0x0f9ddd0be2991629 := no true
    simp only [Bind.bind,SolanaM.bind,decide_eq_true wide,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr rev,beq_eq_false_iff_ne.mpr price]
    rfl
  rw [decide_eq_false wide]
  rfl

end Program.FirmRoute
