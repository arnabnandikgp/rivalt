import PlacementIndividualRated
import PlacementVisits

namespace Program.PlacementIndividualQuote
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

open PlacementIndividualTerms (Valid call)
open PlacementMarketRead (Footprint)

open PlacementIndividualRated (Reached quote raw Source charge)

open PlacementPostingPrice (fee)

def Covers (b : Book) (y : PlacementBank.Rows) :=
  ∀ x ∈ b.xs, x.account.key ∈ PlacementCrossPrefix.used b (selected b y.market) (PlaceIndex.count b.m)

def Exact (msg : Bytes) (prior : Ptr) (cost next : Int) :=
  let total := UInt64.ofNat next.toNat
  next = (total.toNat : Int) ∧ cost = ((total-prior-fee msg).toNat : Int)

variable (c : Reached s a w v p len xs (book s p len ctx xs e dir map) i)
    (ok : Valid (book s p len ctx xs e dir map) rt (BankWire.message s p xs len)
      (rows s p xs) prior)
    (q : quote (book s p len ctx xs e dir map) (rows s p xs)
      (BankWire.message s p xs len) prior = some (cost,next))

include c

theorem coverage (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false) :
    PlacementExtras.complete (count xs) (w.readU64 (ctx+32)) = true ↔
      Covers (book s p len ctx xs e dir map) (rows s p xs) :=
  PlacementVisits.complete (PlacementBankTail.size ready h) (PlacementBankTail.limit ready)
    c.output.tracked

include ok q

theorem source :
    Exact (BankWire.message s p xs len) prior cost next ∧
    Source s v p len xs (book s p len ctx xs e dir map) i rt prior (UInt64.ofNat next.toNat) := by
  obtain ⟨fmt,id,_,_,policy,_,_,priorOk,_⟩ := ok
  have depth := c.data.depth
  unfold quote PlacementCrossQuote.quote PlacementMarketQuote.expected at q
  obtain ⟨eq,exactCost,funded⟩ := PlacementIndividualBookSequence.charge
    (cash:=word (book s p len ctx xs e dir map).m 83) (prior:=prior) c.data.sources.message fmt q
  exact ⟨⟨eq,exactCost⟩,c.data.booking,c.data.sources,c.data.order,c.data.owner,c.data.signer,
    c.data.after,c.data.width,by omega,fmt,policy,id,priorOk,funded⟩

end Program.PlacementIndividualQuote
