import PlacementIndividualBranch
import PlacementIndividualAliasAdmission
import PlacementAliasSlot
import PlacementOutputEntry

namespace Program.PlacementIndividualEntry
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

open PlacementIndividualBranch (Services Checks Outcome)
open PlacementOutputEntry (Refused)
open PlacementAliasSlot (Passive)

/-- Canonical serialization and address services are external. Neither a
successful quote nor the existence of every witness is assumed. -/
structure Context (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (keys : Nat → Key)
    (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) : Prop where
  tag : (BankWire.message s p xs len).take 8 = PlaceShape.selector false
  h : PlacementRawEntry.Runtime s p xs len e
  clock : PlacementBankClock.Runtime s e
  room : 5544 ≤ s.stackSp.toNat
  service : rt.find = e.derive
  canonical : Ready s p xs len height e false → BankAlias.Canonical xs keys
  passive : Ready s p xs len height e false → Passive xs
  calls : Ready s p xs len height e false → Tail xs keys →
    ∀ t, headers p len xs s = .ok () t → Services s t p len xs e rt dir map

def Accept (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (dir : RiskWire.Directory)
    (map : Nat → RiskWire.Keys) :=
  BankOriginal.Unique xs ∧ Ready s p xs len height e false ∧ Checks s p len xs e rt dir map

variable (c : Context s p len height xs e rt keys dir map)
include c

theorem dispatch :
    PlacementEntry.run p height s = .ok () u ↔
      Ready s p xs len height e false ∧ ∃ t, headers p len xs s = .ok () t ∧
        Read s t e ∧ branch p len xs false (ptr t) (stamp t) = .ok () u := by
  rw [PlacementBankStep.accepted c.h c.clock]
  constructor
  · rintro ⟨b,ready,next⟩
    cases b with
    | true =>
      have eq : PlaceShape.selector false = PlaceShape.selector true := c.tag.symm.trans ready.2.1.1.1
      exact (by decide : PlaceShape.selector false ≠ PlaceShape.selector true) eq |>.elim
    | false =>
      have input := PlacementRawEntry.input c.h ready.1
      obtain ⟨t,ok⟩ := (PlacementBankInput.fixed input).iff.mpr ready.2.1.2.1
      exact ⟨ready,t,ok,next t ok⟩
  · rintro ⟨ready,t,ok,step⟩
    refine ⟨false,ready,?_⟩
    intro v op
    rw [ok] at op
    cases op
    exact step

theorem tail (ready : Ready s p xs len height e false) (all : BankOriginal.Unique xs) : Tail xs keys :=
  ⟨c.canonical ready,fun j _ lt => all j lt,fun j lo lt => c.passive ready j lo lt (all j lt)⟩

theorem accepted (ok : PlacementEntry.run p height s = .ok () u) :
    Accept s p len height xs e rt dir map ∧
    ∃ t, headers p len xs s = .ok () t ∧ Read s t e ∧ Outcome s t u p len xs e rt dir map := by
  obtain ⟨ready,t,op,rd,step⟩ := (dispatch c).mp ok
  have room := c.room
  have later := PlacementIndividualAliasAdmission.original c.h ready rd (by omega) step
  have all : BankOriginal.Unique xs := by
    intro j lt
    by_cases early : j < 10
    · exact PlacementRawShape.original ready.1.2 j early
    · exact later j (by omega) lt
  have orig := tail c ready all
  obtain ⟨yes,out⟩ := PlacementIndividualBranch.accepted c.h ready orig room rd
    (c.calls ready orig t op) step
  exact ⟨⟨all,ready,yes⟩,t,op,rd,out⟩

theorem decision :
    (∃ u, PlacementEntry.run p height s = .ok () u) ↔ Accept s p len height xs e rt dir map := by
  constructor
  · rintro ⟨u,ok⟩
    exact (accepted c ok).1
  · rintro ⟨all,ready,checks⟩
    have input := PlacementRawEntry.input c.h ready.1
    obtain ⟨t,ok⟩ := (PlacementBankInput.fixed input).iff.mpr ready.2.1.2.1
    have rd := PlacementBankClock.read c.clock input.low ((PlacementBankInput.fixed input).frame t ok)
    have orig := tail c ready all
    obtain ⟨u,step⟩ := (PlacementIndividualBranch.decision c.h ready orig c.room rd
      (c.calls ready orig t ok)).mpr checks
    exact ⟨u,(dispatch c).mpr ⟨ready,t,ok,rd,step⟩⟩

end Program.PlacementIndividualEntry
