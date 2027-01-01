import PlacementIndividualPriceBridge
import PlacementIndividualSuffix
import PlacementIndividualBookFinal

namespace Program.PlacementIndividualTerms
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

open PlacementIndividualLink (marketId Linked)
open PlacementCrossResult (Allowed Output)
open PlacementIndividualBookFunds (opening)
open PlacementIndividualBookDecision (Admitted)
open PlacementIndividualBookFinal (Final)
open PlacementIndividualSuffix (finish)
open PlaceBinding (generation)
open CrossApproval (revision)
variable {a y : SvmState} {i : Nat} {cost next : Int}

/-- All terms refer to the initial rows and signed message. -/
def Valid (b : Book) (rt : StartRule.Runtime) (msg : Bytes) (y : PlacementBank.Rows) (prior : Ptr) :=
  PlaceShape.Format msg false ∧ IndividualIdentity.Identified rt b.m.account.key y.order ∧
  IndividualPrior.Matches y.order y.exec y.market (revision msg) ∧
  PlaceVector.Ready b.m false ∧ PlaceTerms.Policy msg ∧
  TradeDecision.Valid y.status y.risk b.e.clock.slot b.e.clock.time ∧
  RouteRule.Valid (msg.drop 28) y.sig y.market b.m y.exec y.risk y.actor.account.key
    (generation msg) b.e.clock.slot b.e.clock.time ∧
  IndividualPrior.Prior y.order (revision msg) (generation msg) (word b.m 91) prior.toNat ∧
  Linked b y.exec y.market ∧ Allowed b (selected b y.market) ∧
  (generation msg).toNat = PlacementCrossFinish.generation b (selected b y.market)

def call (t z : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (bump : UInt8) :=
  let a := state z p len xs (ptr t)
  order t p len xs (base z) (a.readU64 (ptr t)) (a.readU64 (ptr t+32)) bump

variable (facts : Prepared s t z p len xs e rt dir map bump)
include facts

theorem decision :
    (∃ w, call t z p len xs bump (state z p len xs (ptr t)) = .ok prior w) ↔
    Valid (book s p len (base z) xs e dir map) rt (BankWire.message s p xs len)
      (rows s p xs) prior := by
  unfold call order
  refine Iff.trans (PlacementIndividualApproval.decision (book:=book s p len (base z) xs e dir map)
    facts.images facts.env facts.layout) ?_
  simp only [PlacementIndividualApproval.Accept,PlacementIndividualRequest.Terms,
    PlaceBinding.Route,facts.clock.slot,facts.clock.now,and_assoc]
  rfl

theorem covered (ok : call t z p len xs bump (state z p len xs (ptr t)) = .ok prior w) :
    Valid (book s p len (base z) xs e dir map) rt (BankWire.message s p xs len)
      (rows s p xs) prior :=
  (decision facts).mp ⟨w,ok⟩

end Program.PlacementIndividualTerms
