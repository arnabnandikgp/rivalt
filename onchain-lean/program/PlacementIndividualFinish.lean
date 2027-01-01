import PlacementIndividualQuote

namespace Program.PlacementIndividualFinish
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

def Enough (b : Book) (y : PlacementBank.Rows) (msg : Bytes) (prior total : Ptr) :=
  revision msg ≠ 0xffffffffffffffff ∧ Covers b y ∧
    Admitted y.ma y.exec (raw b y) (word y.ma 91-prior) (total-prior) (opening y.order) true

def Posted (s v u : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (b : Book) (i : Nat) (rt : StartRule.Runtime) (prior total : Ptr) :=
  let x := slots p xs len
  let y := rows s p xs
  Final v u (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.order) i y.ma y.exec y.order (raw b y)
    (BankWire.message s p xs len) rt y.actor.account.key prior total true

def settle (s w v : SvmState) (p len ctx : Ptr) (xs : List SerializedAccSpec)
    (i : Nat) (prior total : Ptr) :=
  commit p len xs (endArgs s p xs len) prior (w.readU64 (ctx+32))
    (PlacementMarketMove.slot (dataPtr (slots p xs len).ma) i) (word (rows s p xs).ma 91) total v

variable (c : Reached s a w v p len xs (book s p len ctx xs e dir map) i)
    (ok : Valid (book s p len ctx xs e dir map) rt (BankWire.message s p xs len)
      (rows s p xs) prior)
    (q : quote (book s p len ctx xs e dir map) (rows s p xs)
      (BankWire.message s p xs len) prior = some (cost,next))
variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false)

include c ok q h ready

theorem accepted (op : settle s w v p len ctx xs i prior (UInt64.ofNat next.toNat) = .ok () u) :
    let b := book s p len ctx xs e dir map
    let total := UInt64.ofNat next.toNat
    Enough b (rows s p xs) (BankWire.message s p xs len) prior total ∧
      Exact (BankWire.message s p xs len) prior cost next ∧ Posted s v u p len xs b i rt prior total := by
  obtain ⟨exactCost,src⟩ := PlacementIndividualQuote.source c ok q
  unfold settle at op
  rw [PlacementIndividualSuffix.settle src] at op
  split at op
  · cases op
  · rename_i rev
    have yes := PlacementIndividualBookFinal.committed src op
    have done := yes.complete
    have enough := (PlacementIndividualBookSequence.decision src).mp ⟨u,op⟩
    rw [done] at yes enough
    exact ⟨⟨rev,(PlacementIndividualQuote.coverage c h ready).mp done,enough⟩,exactCost,yes⟩

theorem success (yes : Enough (book s p len ctx xs e dir map) (rows s p xs)
    (BankWire.message s p xs len) prior (UInt64.ofNat next.toNat)) :
    ∃ u, settle s w v p len ctx xs i prior (UInt64.ofNat next.toNat) = .ok () u := by
  obtain ⟨rev,all,enough⟩ := yes
  have src := (PlacementIndividualQuote.source c ok q).2
  have done := (PlacementIndividualQuote.coverage c h ready).mpr all
  unfold settle
  rw [PlacementIndividualSuffix.settle src,ite_eq_right rev]
  unfold finish
  exact (PlacementIndividualBookSequence.decision src).mpr (by rw [done];exact enough)

end Program.PlacementIndividualFinish
