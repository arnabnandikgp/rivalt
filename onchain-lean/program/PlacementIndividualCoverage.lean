import PlacementIndividualRoute
import PlacementIndividualBook

namespace Program.PlacementIndividualCoverage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail rest count)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankClock (Read)
open MakerClock (ptr stamp)
open CollectSequence (bind refused)
open CollectRows (Book)
open AccountImage (KeyAt)
open PlacementIndividualFrame (Layout)
open PlacementIndividualLink (Environment)
open PlacementIndividualCallback (Input)
variable {s t u v w z : SvmState} {p len height ctx prior : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {rt : StartRule.Runtime}
    {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {k : Key} {bump : UInt8} {n : Nat}

open PlacementIndividualBank (book Located)
open PlacementLegacyFind (answer)
variable {aux : Ptr}

open PlacementIndividualImages (Images seeds)
open PlacementCrossSetup (Inputs staged)
open PlacementIndividualBank (table)
open CollectTable (input)

open PlacementIndividualSetup (base allocated state initial)
open PlacementIndividualLink (selected)
open PlacementCrossPrefix (Built)
open PlacementCrossVisit (ordinal)

open PlacementIndividualInputs (Mapping Prepared)
open PlacementBankOrder (branch)
open PlacementIndividualApproval (request)
open PlacementIndividualPrice (post)
variable {last used slot aggregate total : Ptr}

open PlacementIndividualRoute (commit order start legacy)
open PlacementIndividualRoute (result)

/-- The mask is read before pricing. Neither pricing nor booking can
replace the value that reaches the completion check. -/
theorem booked (op : commit p len xs last prior used slot aggregate total s = .ok () t) :
    PlacementExtras.complete (count xs) used = true := by
  rw [commit,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),bind (RouteRule.byteLoad ..),bind (RouteRule.intLoad ..),
    bind (RouteRule.byteLoad ..),bind_ok_iff,OwnerContext.one] at op
  obtain ⟨_,_,rest⟩ := op
  rw [bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨_,_,fee⟩ := rest
  rw [bind (RouteRule.wordLoad ..),bind_ok_iff,OwnerContext.one] at fee
  obtain ⟨_,change,_⟩ := fee
  exact PlacementIndividualBook.complete change

theorem complete (op : post ctx (dataPtr (slots p xs len).ma) (OwnerPair.message p xs)
    (dataPtr (slots p xs len).risk) prior (commit p len xs last prior) s = .ok () t) :
    PlacementExtras.complete (count xs) (s.readU64 (ctx+32)) = true := by
  rw [post,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),bind_ok_iff] at op
  obtain ⟨a,v,_,run⟩ := op
  rw [bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),bind_ok_iff] at run
  obtain ⟨_,_,_,done⟩ := run
  exact booked done

theorem entered (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false) (rd : Read s t e)
    (room : 888 ≤ s.stackSp.toNat)
    (ok : branch p len xs false (ptr t) (stamp t) = .ok () u) :
    ∃ z k bump, result t p len xs = some (k,bump) ∧
      Frame (stamp t) z 96 ∧ KeyAt z (buffer (stamp t)) k ∧
      z.readU8 (buffer (stamp t)+32) = bump ∧ start t p len xs (endArgs s p xs len) bump z = .ok () u := by
  rw [PlacementIndividualRoute.parts h ready rd] at ok
  cases ans : result t p len xs with
  | none =>
    obtain ⟨code,v,no⟩ := PlacementLegacyFind.missing ans
    unfold legacy at ok
    rw [refused no] at ok
    cases ok
  | some pair =>
    obtain ⟨key,b⟩ := pair
    have lev := rd.frame.level
    have initial := PlacementBranchStart.frame (s:=stamp t) (by omega)
    have level : (buffer (stamp t)).toNat+40 = (stamp t).stackSp.toNat := initial.level
    obtain ⟨z,call,address,bump,later⟩ := PlacementLegacyFind.returned initial
      (by change 56 ≤ (buffer (stamp t)).toNat;omega) (by omega) ans
    unfold legacy at ok
    rw [bind call] at ok
    exact ⟨z,key,b,rfl,later,address,bump,ok⟩

end Program.PlacementIndividualCoverage
