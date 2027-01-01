import CancelEntryReached
import CancelEntrySlot
import CancelClockCross

namespace Program.CancelEntryCross
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows headers)
open BankReleaseTail (Fresh flag)
open CancelWitnessTail (Clean)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height tail code : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed corrected : Bool}
open CancelClockLookup (lookup number addr order)
open CancelEntryDispatch (markers start)
open CancelIsolatedIndex (count)
open CancelClockService (slot now)
open MakerClock (ptr stamp)
open CancelEntryRoute (direct afterGate handoff)
open CancelEntry (run)
open MakerRoute (num countEq)
open CancelEntryParse (parse few)
open CancelClockResult (Handoff)
open CancelEntryReached (Reached)
open CancelCrossPathInput (selected)
open CancelCrossPathCheck (Check)
open CancelCrossPathRule (Accept)
open CancelRightsBranch (needs)
open CancelCrossPathTotals (Consistent)
variable {answer : Option Bool} {i : Nat}

def keeper (p len : Ptr) (xs : List SerializedAccSpec) (u : SvmState) :=
  CancelKeeperWalk.cross (accPtr p xs 1) (OwnerPair.program p xs len) (accPtr p xs 7)
    (count xs) (ptr u) (dataPtr (accPtr p xs 4))

def result (corrected : Bool) (p len tail : Ptr) (xs : List SerializedAccSpec)
    (s u : SvmState) :=
  CancelCrossPath.run corrected (keyPtr (accPtr p xs 0)) (dataPtr (accPtr p xs 4))
    (keyPtr (accPtr p xs 4)) (dataPtr (accPtr p xs 5)) (dataPtr (accPtr p xs 6)) tail
    (slot u) (now u) (CancelShape.revision (BankWire.message s p xs len)) (count xs)
    (keeper p len xs u) (stamp u)

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e false)
    (mode : byte (rows s p xs).ma 78 ≠ 0)
    (room : 832 ≤ s.stackSp.toNat)
    (cap : PlaceIndex.count (rows s p xs).ma ≤ 16)
include h got mode room cap

theorem route : CancelEntry.run corrected p height s = result corrected p len tail xs s u := by
  rw [CancelEntryReached.split h got,direct]
  dsimp only [CancelEntryRoute.finish,slots]
  rw [bind got.fixed.bank.mode,beq_eq_false_iff_ne.mpr mode,ite_eq_right (by decide)]
  have input := CancelClockCross.fromHandoff got.fixed room cap
  exact CancelEntrySlot.equivalent input (CancelEntryBounds.low 4 (by decide) got.fixed.bank.input)

variable (review : needs corrected (rows s p xs).ma (rows s p xs).actor.account.key
    (rows s p xs).order 0 (slot u).toNat (now u).toBitVec.toInt = true →
    Check (stamp u) (rows s p xs).ma (keeper p len xs u) answer)
include review

theorem decision :
    (∃ v, CancelEntry.run corrected p height s = .ok () v) ↔
      Accept corrected (rows s p xs).actor.account.key (rows s p xs).ma (rows s p xs).exec
        (rows s p xs).order (slot u) (now u) (CancelShape.revision (BankWire.message s p xs len))
        (count xs) answer := by
  rw [route h got mode room cap]
  exact CancelCrossPathRule.decision (CancelClockCross.fromHandoff got.fixed room cap) review

theorem reconcile (ok : CancelEntry.run corrected p height s = .ok () v)
    (hit : selected (rows s p xs).ma (rows s p xs).exec (rows s p xs).order i)
    (same other : List Nat) (initial : Consistent (rows s p xs).ma (rows s p xs).order i same other) :
    let m := dataPtr (accPtr p xs 4)
    let pos := PlacementMarketMove.slot m i
    (v.readU64 (pos+84)).toNat = same.sum ∧
    (v.readU32 (pos+92)).toNat = same.length ∧
    (v.readU64 (m+91)).toNat = same.sum + other.sum := by
  rw [route h got mode room cap] at ok
  exact CancelCrossPathTotals.reconcile (CancelClockCross.fromHandoff got.fixed room cap)
    review ok hit same other initial

end Program.CancelEntryCross
