import LaneEndInvoke

namespace Program.LaneEndRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts MakerDynamic GovernInput GovernCheck
variable {o b a m l q p pid len : Ptr} {owner budget reg : Raw}
    {e : FirmRule.Env} {xs : List SerializedAccSpec} {keys : Nat → Key} {id : Key}
open LaneEndAddresses
open MakerExitLookup (regKey regResult marginResult)
open MakerExitHeader (checkReg)
open MakerExitRequest (registrationSeeds marginSeeds)
open FirmWriteRule (laneSeeds)
open LaneEndAuthority (BudgetOK RegOK LaneOK PosOK Rights env)
open BankTable (record descriptor)
variable {i used : Nat}
open LaneEndFront ( rights prepare)
open LaneEndCompare (allowed)
open LaneEndResponse (witnesses forecast)
open BankTable (records)
open LaneEndOutcome (Receipt)
variable {find : List Bytes → Option Key} {ix : Bytes} {n : Ptr} {k : Bool} {z : LaneEndWitness.Extra} {op : SolanaM Unit}
open LaneEndBankRows (Prefix ptr)
open LaneEndPostSetup (execute)
open BankWire (message)
open LaneEndAdmission (Rejected)
variable (input : BankObserved.Input s p xs len)

abbrev remaining (xs : List SerializedAccSpec) := UInt64.ofNat xs.length - 6

abbrev call (p len : Ptr) (xs : List SerializedAccSpec) (k : Bool) :=
  LaneEndInvoke.run p (OwnerPair.program p xs len) xs (remaining xs) k

def opcode (k : Bool) : Ptr := if k then 0xecbaac749b9b49eb else 0xff2fda96cf61de1f

def dispatch (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← loadU64 (OwnerPair.message p xs) 0
  let keep := tag == opcode true
  Owner.check (keep || tag == opcode false)
  call p len xs keep

include input

theorem count (many : 6 ≤ xs.length) : 6+(remaining xs).toNat = xs.length := by
  rw [remaining,UInt64.toNat_sub_of_le,MakerRoute.countEq input.wire,show (6:Ptr).toNat = 6 by rfl]
  · omega
  · rw [UInt64.le_iff_toNat_le,MakerRoute.countEq input.wire]
    exact many

theorem few (small : xs.length < 6) : LaneEnd.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ UInt64.ofNat xs.length ≥ 6 := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq input.wire]
    exact Nat.not_le.mpr small
  have parse : Input.parse6 p s = .err Err.notEnoughAccountKeys s := by
    rw [Input.parse6,MakerClock.bind (MakerRoute.num input.wire),decide_eq_false no]
    rfl
  rw [LaneEndStages.compose,LaneEndStages.entry,MakerClock.bind (MakerRoute.num input.wire),
    LaneEndCounter.fail parse]

theorem route (many : 6 ≤ xs.length) :
    LaneEnd.entry p s = dispatch p len xs s := by
  rw [LaneEndStages.compose,LaneEndStages.entry,MakerClock.bind (MakerRoute.num input.wire),
    MakerClock.bind (input.wire.parse6_valid many)]
  rfl

theorem selected (width : 8 ≤ len.toNat) (k : Bool) :
    s.readU64 (OwnerPair.message p xs) = opcode k ↔
      (message s p xs len).take 8 = selector k := by
  have im := (BankLayout.instruction input.wire input.low).2.1
  have tag : encode 8 (opcode k).toNat = selector k := by cases k <;> rfl
  rw [← tag]
  exact AccountImage.tagEq im (by rw [message,BankWire.length];exact width) _

omit input in
theorem width (tag : (message s p xs len).take 8 = selector k) : 8 ≤ len.toNat := by
  have sz : (selector k).length = 8 := by cases k <;> rfl
  rw [← tag,List.length_take,message,BankWire.length] at sz
  omega

theorem tagged (many : 6 ≤ xs.length) (tag : (message s p xs len).take 8 = selector k) :
    LaneEnd.entry p s = call p len xs k s := by
  have fit := width tag
  have yes : len ≥ 8 := UInt64.le_iff_toNat_le.mpr fit
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok (opcode k) s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,(selected input fit k).mpr tag]
  have accept : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true yes,rfl⟩
  rw [route input many,dispatch,MakerClock.bind accept,MakerClock.bind read]
  have keep : (opcode k == opcode true) = k := by cases k <;> rfl
  have ok : Owner.check (k || opcode k == opcode false) s = .ok () s := by cases k <;> rfl
  rw [keep,MakerClock.bind ok]

theorem wrong (many : 6 ≤ xs.length) (no : ¬ ∃ k, (message s p xs len).take 8 = selector k) :
    ∃ code, LaneEnd.entry p s = .err code s := by
  rw [route input many,dispatch]
  by_cases yes : len ≥ 8
  · have fit : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp yes
    have bad (k : Bool) : s.readU64 (OwnerPair.message p xs) ≠ opcode k :=
      fun same => no ⟨k,(selected input fit k).mp same⟩
    refine ⟨Err.invalidAccountData,?_⟩
    simp only [Bind.bind,SolanaM.bind,decide_eq_true yes,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr (bad true),
      beq_eq_false_iff_ne.mpr (bad false),Owner.check]
    rfl
  rw [decide_eq_false yes]
  exact ⟨Err.invalidInstructionData,rfl⟩

end Program.LaneEndRoute
