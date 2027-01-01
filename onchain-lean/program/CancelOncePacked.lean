import CancelOnceHold
import CancelPagePostRepeat

namespace Program.CancelOncePacked
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open CancelGateInput (rows)
variable {s t u w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
variable {e : Governance.Env}
variable {i : Ptr}
open CancelIsolatedBank (position)
variable {z post : SvmState} {ctx : Ptr}
open CancelClockLookup (order)
variable {layout : Raw}
open CancelRenewPosted (Posted)
variable {d y : SvmState} {g : Nat}
open CancelSealPage (data)
variable {j : Ptr}
open CancelSealFull (Receipt)
variable {a : Ptr}
open CancelFinishInput (row)
open CancelFinishRelease (rev)
open CancelRenewSigned (Required priorKeys)
variable {corrected : Bool}
open CancelDistinctSigned (Runtime)
open CancelIsolatedSelection (Chosen)
open CancelIsolatedIndex (Original)
open CancelChooseAuth (Gate)
open CancelOnceHold (Released)
open CancelClockLookup (number)
open CancelEntryIsolated (expired)
open CancelFinishAmount (left)
open CancelPickRule (Selected index)
open CancelPagePostImage (after)
open OrderRule (Active)
variable {rt : StartRule.Runtime} {keys : Nat → Key} {supplyFn : Ptr → RiskWire.Keys}
variable {page : Raw} {id revision total : Ptr} {flag : Bool}

/-- The lookup may still find the terminal ID, but it can never release
another hold from these bytes. No generation match is assumed. -/
structure Closed (post : SvmState) (a : Ptr) (page : Raw) (id revision total : Ptr)
    (flag : Bool) : Prop where
  stored : ∃ y, CancelPagePostResult.Posted y post a page id revision total flag
  cleared : (Active (after page id revision flag)).testBit (index id) = false
  others : ∀ j, j < 16 → index id ≠ j →
    (Active (after page id revision flag)).testBit j = (Active page).testBit j ∧
      PlacementSiblingRow.bytes (after page id revision flag) j = PlacementSiblingRow.bytes page j
  inactive : ¬RestingBalance.opened (CancelPagePostImage.closed page id revision flag)
    (IndividualRead.terms (CancelPagePostImage.closed page id revision flag))
  repeatLookup : CancelPick.select a id post = .ok (CancelPagePostStore.tail a page id) post ∧
    CancelFunds.active (CancelPagePostStore.tail a page id) post = .err 6025 post

theorem terminal (posted : CancelPagePostResult.Posted y post a page id revision total flag)
    (ok : Selected page id) : Closed post a page id revision total flag := by
  exact ⟨⟨y,posted⟩,CancelPagePostRead.cleared posted,
    fun j lt neq => ⟨(CancelPagePostRead.sibling posted lt neq).1,posted.layout.siblings j lt neq⟩,
    (CancelFinal.noHold posted.changed).2,CancelPagePostRepeat.repeatLookup posted ok⟩

theorem complete (h : Runtime s p len height xs e rt keys supplyFn corrected)
    (tag : (BankWire.message s p xs len).take 8 = CancelShape.selector true)
    (ok : CancelEntry.run corrected p height s = .ok () post) :
    Original xs ∧ Gate s p len height xs e rt true ∧
    ∃ i ctx, Chosen s p xs e i ∧ Required s p len i xs e (supplyFn i) corrected true ∧
      Receipt s post p len ctx i xs e true (priorKeys s p len i xs e (supplyFn i) corrected true) ∧
      Released (position s p xs i) (position post p xs i) (row s p len xs true) ∧
      Closed post (data p xs 6) (rows s p xs).order (number s p len xs true)
        (rev s p len xs) (left (position s p xs i) (row s p len xs true))
        (expired s p len xs e true) := by
  obtain ⟨orig,gate,i,ctx,hit,rule,receipt⟩ := CancelDistinctFinal.complete h tag ok
  obtain ⟨t,u,tail,got⟩ := (CancelChooseAuth.handoff h.bank h.time h.order).mpr gate
  have ready : CancelPackedLookupDecision.Ready s t p xs len e := got.fixed.lookup.ready
  obtain ⟨w,d,z,y,g,_,_,_,output,_⟩ := receipt.stages
  exact ⟨orig,gate,i,ctx,hit,rule,receipt,CancelOnceHold.released got rule receipt,
    terminal (y:=y) output ready.selected⟩

end Program.CancelOncePacked
