import PlacementIndividualTotals

namespace Program.PlacementIndividualSigned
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
variable {last used aggregate total : Ptr}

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

open PlacementIndividualQuote (Exact Covers)

open PlacementIndividualFinish (Enough Posted settle)

open PlacementIndividualAdmission (Eligible Receipt)
open PlacementRoute (headers)

open PlacementIndividualBranch (Services Checks Outcome)
open PlacementOutputEntry (Refused)
open PlacementAliasSlot (Passive)

open PlacementIndividualEntry (Context Accept)
open PlacementIndividualBookFunds (previous)
open PlacementIndividualUnchanged (Outside events)
open PlacementMarketMove (slot)
open PlacementPostingPrice (fee)

open PlacementIndividualTotals (Consistent Accounted)

/-- Exact quote, account writes, event, decoded reservation and
reconciliation against arbitrary initial sibling reservations. -/
def Output (s u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (dir : RiskWire.Directory)
    (map : Nat → RiskWire.Keys) :=
  let msg := BankWire.message s p xs len
  let y := rows s p xs
  ∃ t z bump prior cost next w v i,
    let b := book s p len (base z) xs e dir map
    let total := UInt64.ofNat next.toNat
    headers p len xs s = .ok () t ∧ Read s t e ∧ Prepared s t z p len xs e rt dir map bump ∧
    Valid b rt msg y prior ∧ quote b y msg prior = some (cost,next) ∧
    Enough b y msg prior total ∧ Exact msg prior cost next ∧
    Reached s (state z p len xs (ptr t)) w v p len xs b i ∧
    Posted s v u p len xs b i rt prior total ∧
    traceOf u = traceOf (OwnerTriple.logged s (events msg y prior total)) ∧
    BankRegion.Only s u p xs (fun n => n = 7 ∨ n = 8 ∨ n = 9) ∧
    (∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside p len xs j → u.mem j = s.mem j) ∧
    ∀ same other, Consistent y (raw b y) same other → Accounted u p len xs i prior total same other
variable (c : Context s p len height xs e rt keys dir map)
include c

theorem complete (ok : PlacementEntry.run p height s = .ok () u) :
    Accept s p len height xs e rt dir map ∧ BankAlias.Distinct keys xs.length ∧
    Output s u p len xs e rt dir map := by
  obtain ⟨yes,t,op,rd,z,bump,facts,prior,cost,next,w,v,i,valid,q,enough,exactCost,seen,out⟩ :=
    PlacementIndividualEntry.accepted c ok
  have src := (PlacementIndividualQuote.source seen valid q).2
  exact ⟨yes,(BankAlias.distinct (c.canonical yes.2.1)).mp yes.1,
    t,z,bump,prior,cost,next,w,v,i,op,rd,facts,valid,q,enough,exactCost,seen,out,
    PlacementIndividualUnchanged.trace facts seen out,
    PlacementIndividualUnchanged.only facts seen out c.h yes.2.1,
    fun _ => PlacementIndividualUnchanged.kept facts seen out,
    PlacementIndividualTotals.reconcile src out⟩

theorem refused : Refused s p height ↔ ¬ Accept s p len height xs e rt dir map := by
  rw [← PlacementIndividualEntry.decision c]
  constructor
  · rintro ⟨code,t,err,_⟩ ⟨u,ok⟩
    rw [err] at ok
    cases ok
  · exact fun no => BankShape.rollback no

theorem duplicate (alias : ¬ BankOriginal.Unique xs) : Refused s p height :=
  (refused c).mpr fun yes => alias yes.1

end Program.PlacementIndividualSigned
