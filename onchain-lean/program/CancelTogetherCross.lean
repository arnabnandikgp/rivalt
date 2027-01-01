import CancelTogetherRead

namespace Program.CancelTogetherCross
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
open CancelIsolatedIndex (count Original)
open CancelEntryReached (Reached)
open CancelWalkBank (Tail)
open CancelWalkSigned (required Service)
open CancelClockService (slot)
open CancelCrossPathInput (selected)
variable {s t u v post : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
variable {i : Nat} {corrected : Bool}

open CancelSealPage (data)
open CancelCrossReleaseRule (debit left)
open CancelFinishRelease (rev)
open IndividualRead (terms)
open CancelTogetherRule (snapshot policy)
open CancelTogetherBank (writes)
open CancelCrossPathTotals (Consistent)
open CollectTable (input)

def breach (b : CollectRows.Book) :=
  let n := PlaceIndex.count b.m
  Cross.accountSet b.xs (CancelWalkPrefix.used b n) = true ∧
  CancelHealth.breach (word b.m 83).toNat (CancelWalkPrefix.rows b n) ∧
  CollectRows.Parsed b n (CancelWalkPrefix.rows b n)

def changed (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (i : Nat) :=
  let y := rows s p xs
  let m := data p xs 4
  let r := data p xs 5
  let a := data p xs 6
  let q := PackedBytes.atOffset a (terms y.order)
  let pos := PlacementMarketMove.slot m i
  let cost := debit y.order
  let total := left y.ma y.order
  let expired := CancelRightsTime.due y.order 0 e.clock.slot e.clock.time
  let revision := rev s p len xs
  selected y.ma y.exec y.order i ∧
  (∃ v, CancelCrossPostFrame.Receipt v post m r i y.ma y.exec a q y.order
    revision cost total expired true) ∧
  CancelCrossPostRead.Readback s post m r i y.ma y.exec cost total ∧
  cost.toNat = RestingBalance.held y.order (terms y.order) ∧
  (post.readU64 (m+91)).toNat + cost.toNat = (word y.ma 91).toNat ∧
  (∀ x, CancelFunds.release q revision x post = .err 6025 post) ∧
  (∀ same other, Consistent y.ma y.order i same other →
    (post.readU64 (pos+84)).toNat = same.sum ∧
    (post.readU32 (pos+92)).toNat = same.length ∧
    (post.readU64 (m+91)).toNat = same.sum+other.sum) ∧
  BankRetain.Preserved (input s) post p xs len writes ∧
  traceOf post = traceOf (OwnerTriple.logged s
    [RestingPayload.payload (CancelFinal.after y.order revision expired false).data
      (terms y.order) total])

def Receipt (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (corrected : Bool) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :=
  let y := rows s p xs
  (CancelRightsBranch.needs corrected y.ma y.actor.account.key y.order 0 e.clock.slot e.clock.time =
    true → breach (snapshot s p xs e dir map)) ∧
  ∃ i, changed s post p len xs e i

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e false)
    (mode : byte (rows s p xs).ma 78 ≠ 0)
include h got mode
variable (room : 4928 ≤ s.stackSp.toNat)
    (suffix : required corrected s u p xs → Original xs → Tail xs keys)
    (svc : required corrected s u p xs → Original xs → Service s u p len xs e dir map)
include room suffix svc

theorem complete (ok : CancelEntry.run corrected p height s = .ok () post) :
    Receipt s post p len xs e corrected dir map := by
  have cap := CancelTogetherBound.bounded h got mode ok
  have orig := CancelAliasSigned.original h got room cap mode dir map ok
  have tailSvc := fun need => suffix need orig
  have addresses := fun need => svc need orig
  have review := CancelWalkSigned.check h got room cap tailSvc addresses
  constructor
  · intro need
    rw [← CancelTogetherRule.read got]
    apply CancelWalkSigned.keeperBreach h got room cap tailSvc addresses mode ok
    unfold required
    rw [got.fixed.slotValue,got.fixed.timeValue]
    exact need
  have src := CancelClockCross.fromHandoff got.fixed (by omega) cap
  have op := ok
  rw [CancelEntryCross.route h got mode (by omega) cap,CancelEntryCross.result] at op
  obtain ⟨_,i,v,used,hit,step,out,rd,cost,total,once⟩ :=
    CancelCrossPathReceipt.result src review op
  have start := got.fixed.bank.frame
  have fr := compose start step
  have visible := CancelCrossPathTotals.visible (i:=i) src review op
  have postSrc := CancelCrossPathInput.Input.post src hit.2.1
  have held := CancelTogetherBank.preserve h got orig postSrc
    (fun j hi off away => visible.2.2 j hi off away hit)
  have low := Nat.le_trans h.bank.low (CancelEntryBounds.low 4 (by decide) got.fixed.bank.input)
  have r := CancelTogetherRead.readback fr low postSrc.cross rd
  have log := visible.1.trans (OwnerEmit.loggedTrace _ start.trace)
  rw [got.fixed.slotValue,got.fixed.timeValue] at log out
  have offset : tail = PackedBytes.atOffset (data p xs 6) (terms (rows s p xs).order) :=
    got.fixed.lookup.offset
  rw [offset] at out once
  exact ⟨i,hit,⟨v,out⟩,r,cost,total,once,
    CancelEntryCross.reconcile h got mode (by omega) cap review ok hit,held,log⟩

end Program.CancelTogetherCross
