import CancelWalkBank
import CancelCrossPathReceipt

namespace Program.CancelWalkSigned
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

open CancelWalkBank (book Tail)
open CancelWalkCheck (answer)
open CancelClockService (slot now)
open CancelEntryCross (keeper)
open CancelCrossPathRule (Accept)
open CancelRightsBranch (needs)
open CancelWalkPrefix (Built)

/-- Only reached market/state/risk address services and canonical field
widths are supplied here. The caller does not supply a health decision. -/
def Service (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :=
  let b := book s u p xs e dir map
  ∀ z, PlacementMarkets.setup b.ctx (accPtr p xs 1) (OwnerPair.program p xs len)
      (accPtr p xs 7) (count xs) (ptr u) (allocated (stamp u)) = .ok () z →
    ∀ i < PlaceIndex.count b.m, ∀ cash w, Built b z cash i w → PlacementCrossSnapshot.Mapped b w i

def required (corrected : Bool) (s u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  let y := rows s p xs
  needs corrected y.ma y.actor.account.key y.order 0 (slot u).toNat (now u).toBitVec.toInt = true

def allowed (corrected : Bool) (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :=
  let y := rows s p xs
  Accept corrected y.actor.account.key y.ma y.exec y.order (slot u) (now u)
    (CancelShape.revision (BankWire.message s p xs len)) (count xs) (answer (book s u p xs e dir map))

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e false)
    (room : 4928 ≤ s.stackSp.toNat) (cap : PlaceIndex.count (rows s p xs).ma ≤ 16)
    (suffix : required corrected s u p xs → Tail xs keys)
    (svc : required corrected s u p xs → Service s u p len xs e dir map)
include h got room cap suffix svc

theorem check (need : required corrected s u p xs) :
    CancelCrossPathCheck.Check (stamp u) (rows s p xs).ma (keeper p len xs u)
      (answer (book s u p xs e dir map)) := by
  have depth : (stamp u).stackSp.toNat+600 = s.stackSp.toNat := got.fixed.bank.frame.level
  have init := CancelWalkBank.initial h (suffix need) got (by omega) dir map
  exact CancelWalkCheck.check (b:=book s u p xs e dir map)
    ⟨rfl,by omega,cap,init,svc need⟩

variable (mode : byte (rows s p xs).ma 78 ≠ 0)
include mode

theorem complete :
    (∃ v, CancelEntry.run corrected p height s = .ok () v) ↔
      allowed corrected s u p len xs e dir map :=
  CancelEntryCross.decision h got mode (by omega) cap (check h got room cap suffix svc)

theorem refused :
    ¬ allowed corrected s u p len xs e dir map ↔
      ∃ code v, CancelEntry.run corrected p height s = .err code v ∧
        OwnerReceipt.visible s (CancelEntry.run corrected p height s) = s := by
  rw [← complete h got room cap suffix svc mode]
  constructor
  · exact BankShape.rollback
  · rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
    rw [err] at ok;contradiction

theorem keeperBreach (op : CancelEntry.run corrected p height s = .ok () v)
    (need : required corrected s u p xs) :
    let b := book s u p xs e dir map
    let n := PlaceIndex.count b.m
    Cross.accountSet b.xs (CancelWalkPrefix.used b n) = true ∧
    CancelHealth.breach (word b.m 83).toNat (CancelWalkPrefix.rows b n) ∧
    CollectRows.Parsed b n (CancelWalkPrefix.rows b n) := by
  have admit : allowed corrected s u p len xs e dir map :=
    (complete (corrected:=corrected) (dir:=dir) (map:=map) h got room cap suffix svc mode).mp ⟨v,op⟩
  unfold allowed CancelCrossPathRule.Accept at admit
  unfold required at need
  simp only [need,ite_true] at admit
  exact CancelWalkCheck.covered (b:=book s u p xs e dir map) admit.1

end Program.CancelWalkSigned
