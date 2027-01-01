import PlacementIndividualAdmission
import PlacementIndividualLookup

namespace Program.PlacementIndividualBranch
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

open PlacementIndividualQuote (Exact Covers)

open PlacementIndividualFinish (Enough Posted settle)

open PlacementIndividualAdmission (Eligible Receipt)
open PlacementRoute (headers)

structure Services (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (dir : RiskWire.Directory)
    (map : Nat → RiskWire.Keys) : Prop where
  address : result t p len xs = rt.find (seeds s p xs)
  mapping : ∀ z bump, legacy t p len xs (prepared (stamp t)) = .ok bump z →
    Mapping (book s p len (base z) xs e dir map) (rows s p xs).market (state z p len xs (ptr t))

def Checks (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (dir : RiskWire.Directory)
    (map : Nat → RiskWire.Keys) :=
  Eligible (book s p len (s.stackSp-1144) xs e dir map) rt (BankWire.message s p xs len) (rows s p xs)

def Outcome (s t u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (dir : RiskWire.Directory)
    (map : Nat → RiskWire.Keys) :=
  ∃ z bump, Prepared s t z p len xs e rt dir map bump ∧
    Receipt s u (state z p len xs (ptr t)) p len xs (book s p len (base z) xs e dir map) rt

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false)
    (tail : Tail xs keys) (room : 5544 ≤ s.stackSp.toNat)
    (rd : Read s t e) (svc : Services s t p len xs e rt dir map)
include h ready tail room rd svc

theorem located (found : rt.find (seeds s p xs) = some (k,bump)) :
    ∃ z, Prepared s t z p len xs e rt dir map bump ∧ base z = s.stackSp - 1144 ∧
      branch p len xs false (ptr t) (stamp t) = start t p len xs (endArgs s p xs len) bump z := by
  obtain ⟨z,op,fr,key,byte⟩ := PlacementIndividualLookup.returned h ready rd room
    (svc.address.trans found)
  have facts := PlacementIndividualInputs.readyAt h ready tail rd fr (by omega)
    key byte found (svc.mapping z bump op)
  exact ⟨z,facts,PlacementIndividualLookup.ctx rd fr room,
    by rw [PlacementIndividualRoute.parts h ready rd,bind op]⟩

theorem accepted (op : branch p len xs false (ptr t) (stamp t) = .ok () u) :
    Checks s p len xs e rt dir map ∧ Outcome s t u p len xs e rt dir map := by
  obtain ⟨_,k,bump,found,_⟩ := PlacementIndividualCoverage.entered h ready rd (by omega) op
  obtain ⟨z,facts,addr,run⟩ := located h ready tail room rd svc (svc.address.symm.trans found)
  rw [run] at op
  refine ⟨?_,z,bump,facts,PlacementIndividualAdmission.accepted h ready facts room op⟩
  unfold Checks
  rw [← addr]
  exact (PlacementIndividualAdmission.decision h ready facts room).mp ⟨u,op⟩

theorem decision :
    (∃ u, branch p len xs false (ptr t) (stamp t) = .ok () u) ↔ Checks s p len xs e rt dir map := by
  constructor
  · rintro ⟨u,op⟩
    exact (accepted h ready tail room rd svc op).1
  · intro yes
    have found : rt.find (seeds s p xs) =
        some ((rows s p xs).order.account.key,byte (rows s p xs).order 9) := by
      obtain ⟨_,_,_,ok,_⟩ := yes
      exact ok.2.1.2.2.2
    obtain ⟨z,facts,addr,run⟩ := located h ready tail room rd svc found
    rw [run,PlacementIndividualAdmission.decision h ready facts room,addr]
    exact yes

end Program.PlacementIndividualBranch
