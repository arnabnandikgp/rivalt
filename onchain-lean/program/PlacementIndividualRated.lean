import PlacementIndividualTerms

namespace Program.PlacementIndividualRated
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

def quote (b : Book) (y : PlacementBank.Rows) (msg : Bytes) (prior : Ptr) :=
  PlacementCrossQuote.quote b (selected b y.market) (marketId y.market)
    msg y.risk (word b.m 83) prior

def raw (b : Book) (y : PlacementBank.Rows) :=
  PlacementCrossSelected.raw b (selected b y.market) (marketId y.market)

def charge (s : SvmState) (p len ctx : Ptr) (xs : List SerializedAccSpec) (prior : Ptr) :=
  let x := slots p xs len
  post ctx (dataPtr x.ma) (OwnerPair.message p xs) (dataPtr x.risk)
    prior (commit p len xs (endArgs s p xs len) prior)

def Source (s v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (b : Book)
    (i : Nat) (rt : StartRule.Runtime) (prior total : Ptr) :=
  let y := rows s p xs
  PlacementIndividualSuffix.Inputs v p len xs i y.ma y.exec y.order (raw b y)
    (BankWire.message s p xs len) rt y.actor.account.key prior total

structure Reached (s a w v : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (b : Book) (i : Nat) : Prop where
  output : Output b a w (selected b (rows s p xs).market) (marketId (rows s p xs).market) i
  frame : Footprint w v b.ctx
  data :
    let x := slots p xs len
    let y := rows s p xs
    PlacementIndividualPriceBridge.Prepared a v b (OwnerPair.message p xs) (dataPtr x.exec)
      (dataPtr x.risk) (keyPtr x.ma) (dataPtr x.order) (keyPtr x.actor)
      (BankWire.message s p xs len) y.exec y.risk y.order y.actor.account.key y.market i

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false)
    (facts : Prepared s t z p len xs e rt dir map bump)
    (room : 5544 ≤ s.stackSp.toNat)
    (op : call t z p len xs bump (state z p len xs (ptr t)) = .ok prior w)
include h ready facts room op

theorem run :
    let a := state z p len xs (ptr t)
    let b := book s p len (base z) xs e dir map
    let msg := BankWire.message s p xs len
    let y := rows s p xs
    ∃ i v, Reached s a w v p len xs b i ∧
      charge s p len (base z) xs prior w =
        match quote b y msg prior with
        | none => .err 6012 v
        | some (_,n) => commit p len xs (endArgs s p xs len) prior (w.readU64 (base z+32))
            (PlacementMarketMove.slot b.p i) (word y.ma 91) (UInt64.ofNat n.toNat) v := by
  let b := book s p len (base z) xs e dir map
  have lev := facts.frame.level
  have space : 4400 ≤ (state z p len xs (ptr t)).stackSp.toNat := by omega
  obtain ⟨j,v,out,fr,paid⟩ := PlacementIndividualPrice.run (book:=b) facts.images facts.env facts.layout
    (slot:=(state z p len xs (ptr t)).readU64 (ptr t))
    (now:=(state z p len xs (ptr t)).readU64 (ptr t+32)) (prior:=prior) (t:=w)
    op (commit p len xs (endArgs s p xs len) prior)
  have data := PlacementIndividualPriceBridge.ready (book:=b) facts.images facts.env facts.layout
    (slot:=(state z p len xs (ptr t)).readU64 (ptr t))
    (now:=(state z p len xs (ptr t)).readU64 (ptr t+32)) (prior:=prior)
    (PlacementIndividualPriceLayout.layout h ready) space op out fr
  exact ⟨j,v,⟨out,fr,data⟩,paid⟩

end Program.PlacementIndividualRated
