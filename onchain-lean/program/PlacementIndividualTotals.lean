import PlacementIndividualEntry
import PlacementIndividualUnchanged

namespace Program.PlacementIndividualTotals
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

/-- These lists represent the other funded orders on the selected
market and on all other markets. They exclude the order being placed. -/
def Consistent (y : PlacementBank.Rows) (row : Bytes) (same other : List Nat) :=
  Wire.read row 84 8 = same.sum + previous y.order ∧
  Wire.read row 92 4 = same.length + RestingSlot.bit (!opening y.order) ∧
  (word y.ma 91).toNat = Wire.read row 84 8 + other.sum

def Accounted (u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (i : Nat) (prior total : Ptr) (same other : List Nat) :=
  let x := slots p xs len
  let m := dataPtr x.ma
  let hold := total-prior
  let atSlot := slot m i
  (Individual.fields (dataPtr x.order) >>= PackedRead.amount) u = .ok hold u ∧
    prior.toNat = same.sum + other.sum ∧
    (u.readU64 (atSlot+84)).toNat = same.sum + hold.toNat ∧
    (u.readU32 (atSlot+92)).toNat = same.length + 1 ∧
    (u.readU64 (m+91)).toNat = same.sum + hold.toNat + other.sum

theorem reconcile (src : Source s v p len xs (book s p len ctx xs e dir map) i rt prior total)
    (out : Posted s v u p len xs (book s p len ctx xs e dir map) i rt prior total)
    (same other : List Nat)
    (initial : Consistent (rows s p xs) (raw (book s p len ctx xs e dir map) (rows s p xs)) same other) :
    Accounted u p len xs i prior total same other := by
  obtain ⟨before,num,old⟩ := initial
  have sum := (PlacementIndividualBookFunds.retained src.priorOk).1
  have paid := src.charge.sum
  have eq : (total-prior).toNat = total.toNat-prior.toNat := u64_sub_toNat_noWrap (by omega)
  refine ⟨out.amount,by omega,?_,?_,?_⟩
  · rw [out.reserved]
    omega
  · rw [out.count,num]
    cases opening (rows s p xs).order <;> simp [RestingSlot.bit]
  · rw [out.aggregate]
    omega

end Program.PlacementIndividualTotals
