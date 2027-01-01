import CancelAliasSetup

namespace Program.CancelAliasSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementIndividualSetup (base allocated alloc)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i m n : Nat} {corrected packed : Bool}


open CollectSequence (bind refused)
open CancelWalkBank (book Tail)
open CancelEntryCross (keeper)
open CancelAliasWindow (Window)
open PlacementCrossSetup (staged initialized)

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e false)
    (room : 4928 ≤ s.stackSp.toNat)
include h got room
open CancelWalkSigned (Service required allowed)
open CancelRightsBranch (needs)
open CancelClockService (slot now)

variable (cap : PlaceIndex.count (rows s p xs).ma ≤ 16)
    (mode : byte (rows s p xs).ma 78 ≠ 0)
include cap mode

/-- Even when the suffix has arbitrary aliases, a commit certifies
that every supplied slot is an original. The keeper has to mark all
supplied accounts. The other branch requires an empty suffix. -/
theorem original (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys)
    (op : CancelEntry.run corrected p height s = .ok () v) : Original xs := by
  rw [CancelEntryCross.route h got mode (by omega) cap,CancelEntryCross.result] at op
  have entry := CancelClockCross.fromHandoff got.fixed (by omega) cap
  obtain ⟨i,hit⟩ := CancelCrossPathBranch.reached entry op
  cases branch : needs corrected (rows s p xs).ma (rows s p xs).actor.account.key
      (rows s p xs).order 0 (slot u).toNat (now u).toBitVec.toInt with
  | false =>
    rw [CancelCrossPathBranch.direct entry hit branch] at op
    obtain ⟨_,_,_,post⟩ := (bind_ok_iff ..).mp op
    have zero : count xs = 0 := beq_iff_eq.mp (CancelCrossPostResult.complete post)
    have num := got.fixed.bank.remaining
    rw [zero,show (0:Ptr).toNat = 0 by rfl] at num
    intro j lo hi
    omega
  | true =>
    rw [CancelCrossPathBranch.keeper entry hit branch,bind_ok_iff] at op
    obtain ⟨done,z,check,release⟩ := op
    obtain ⟨_,_,_,post⟩ := (bind_ok_iff ..).mp release
    have yes := CancelCrossPostResult.complete post
    subst done
    exact CancelAliasSetup.original h got room dir map cap check

variable (suffix : required corrected s u p xs → Original xs → Tail xs keys)
    (svc : required corrected s u p xs → Original xs → Service s u p len xs e dir map)
include suffix svc

theorem complete :
    (∃ v, CancelEntry.run corrected p height s = .ok () v) ↔
      Original xs ∧ allowed corrected s u p len xs e dir map := by
  have same (orig : Original xs) :=
    CancelWalkSigned.complete h got room cap (fun need => suffix need orig)
      (fun need => svc need orig) mode
  constructor
  · rintro ⟨z,op⟩
    have orig := original h got room cap mode dir map op
    exact ⟨orig,(same orig).mp ⟨z,op⟩⟩
  · exact fun ⟨orig,yes⟩ => (same orig).mpr yes

theorem refused :
    ¬ (Original xs ∧ allowed corrected s u p len xs e dir map) ↔
      ∃ code v, CancelEntry.run corrected p height s = .err code v ∧
        OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s := by
  rw [← complete h got room cap mode suffix svc]
  constructor
  · exact BankShape.rollback
  · rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
    rw [err] at ok;contradiction

end Program.CancelAliasSigned
