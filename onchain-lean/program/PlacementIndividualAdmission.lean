import PlacementIndividualFinish

namespace Program.PlacementIndividualAdmission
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

def Eligible (b : Book) (rt : StartRule.Runtime) (msg : Bytes) (y : PlacementBank.Rows) :=
  ∃ prior cost next, Valid b rt msg y prior ∧ quote b y msg prior = some (cost,next) ∧
    Enough b y msg prior (UInt64.ofNat next.toNat)

def Receipt (s u a : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (b : Book) (rt : StartRule.Runtime) :=
  let msg := BankWire.message s p xs len
  let y := rows s p xs
  ∃ prior cost next w v i, Valid b rt msg y prior ∧ quote b y msg prior = some (cost,next) ∧
    Enough b y msg prior (UInt64.ofNat next.toNat) ∧ Exact msg prior cost next ∧
    Reached s a w v p len xs b i ∧ Posted s v u p len xs b i rt prior (UInt64.ofNat next.toNat)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false)
    (facts : Prepared s t z p len xs e rt dir map bump)
    (room : 5544 ≤ s.stackSp.toNat)
include h ready facts room

theorem accepted (op : start t p len xs (endArgs s p xs len) bump z = .ok () u) :
    Receipt s u (state z p len xs (ptr t)) p len xs (book s p len (base z) xs e dir map) rt := by
  rw [PlacementIndividualRoute.started,bind_ok_iff] at op
  obtain ⟨prior,w,request,paid⟩ := op
  have ok := (PlacementIndividualTerms.decision (prior:=prior) facts).mp ⟨w,request⟩
  obtain ⟨i,v,c,step⟩ := PlacementIndividualRated.run h ready facts room request
  change charge s p len (base z) xs prior w = .ok () u at paid
  rw [step] at paid
  cases q : quote (book s p len (base z) xs e dir map) (rows s p xs)
      (BankWire.message s p xs len) prior with
  | none => rw [q] at paid;cases paid
  | some pair =>
    obtain ⟨cost,next⟩ := pair
    rw [q] at paid
    obtain ⟨yes,amounts,post⟩ := PlacementIndividualFinish.accepted c ok q h ready paid
    exact ⟨prior,cost,next,w,v,i,ok,q,yes,amounts,c,post⟩

theorem decision :
    (∃ u, start t p len xs (endArgs s p xs len) bump z = .ok () u) ↔
      Eligible (book s p len (base z) xs e dir map) rt (BankWire.message s p xs len) (rows s p xs) := by
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨prior,cost,next,_,_,_,ok,q,yes,_⟩ := accepted h ready facts room op
    exact ⟨prior,cost,next,ok,q,yes⟩
  · rintro ⟨prior,cost,next,ok,q,yes⟩
    obtain ⟨w,op⟩ := (PlacementIndividualTerms.decision facts).mpr ok
    obtain ⟨i,v,c,step⟩ := PlacementIndividualRated.run h ready facts room op
    obtain ⟨u,done⟩ := PlacementIndividualFinish.success c ok q h ready yes
    refine ⟨u,?_⟩
    rw [PlacementIndividualRoute.started,bind_ok_iff]
    refine ⟨prior,w,op,?_⟩
    change charge s p len (base z) xs prior w = .ok () u
    rw [step,q]
    exact done

end Program.PlacementIndividualAdmission
