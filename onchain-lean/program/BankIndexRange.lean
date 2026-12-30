import BankIndexRoom

namespace Program.BankIndexRange
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open Rivalt.Risk BankTable
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key}
    {before after : Raw} {leg : Leg} {mid : UInt32} {delta : Int}
open BankIndexRow BankIndexLeg Portfolio

/- A static bound for the pending coefficient at every legal index.
This is an equivalence over the range, not an assertion that both
endpoints are reachable from a particular funding schedule. -/
def Covers (l : Leg) :=
  (l.funding + l.checkpoint).natAbs + l.q.natAbs * 10^21 ≤ 10^32

theorem allIndices (l : Leg) : Covers l ↔
    ∀ idx : Int, idx.natAbs ≤ 10^21 →
      (l.funding + l.checkpoint - l.q * idx).natAbs ≤ 10^32 := by
  unfold Covers
  constructor
  · intro room idx bound
    have prod := Nat.mul_le_mul_left l.q.natAbs bound
    rw [← Int.natAbs_mul] at prod
    omega
  · intro all
    have low := all (-(10^21)) (by decide)
    have high := all (10^21) (by decide)
    rw [Int.mul_neg] at low
    have mag : (l.q * 10^21).natAbs = l.q.natAbs * 10^21 := by rw [Int.natAbs_mul];rfl
    omega

theorem fits (h : Move before after delta)
    (ok : Portfolio.valid (value before mid leg) = true) (idx : (int after 181 16).natAbs ≤ 10^21)
    (covers : Covers leg) : Portfolio.valid (value after mid leg) = true := by
  apply (BankIndexRoom.exactRoom h ok idx).mpr
  rw [← funding h]
  have limit := (allIndices leg).mp covers (int after 181 16) idx
  rw [pending,value,BankIndexRoom.bound,coefficientLimit]
  exact ⟨by dsimp;omega,by decide⟩

theorem realize (l : Leg) (idx : Int) : Covers (settle l idx 0) ↔ Covers l := by
  simp only [Covers,settle,Int.sub_add_cancel]

end Program.BankIndexRange
