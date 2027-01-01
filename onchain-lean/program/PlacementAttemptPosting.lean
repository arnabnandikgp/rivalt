import PlacementAttemptRoute

namespace Program.PlacementAttemptPosting
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail rest)
open PlacementChosen (Chosen)
open PlacementPositionRule (address Named)
open PlacementPackedCheck (Allowed step)
open PlacementPositionRoute (page)
open PlacementBranchStart (buffer)
open PlacementContext (base state)
open PlacementContextData (spent Inputs)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementBankOrder (branch)
open PlacementSiteGate (Admissible Prepared)
open PlacementRequestTerms (Valid)
open PlacementRequestRoute (prepare post)
open PlacementOutputDecision (Granted Completed)
variable {s t u v w y z : SvmState} {p len height mask i retained : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip : Raw} {k : Key} {b : UInt8} {rt : StartRule.Runtime}

open PlacementOutputEntry (Context)
open PlacementRoute (headers)
open CollectSequence (bind refused)
open PlacementOutputPath (Located)
open PlacementPositionRoute (request)
open PlacementPackedTrailer (rev)
open PlacementPostingPrice (Price Amounts charge)
open PlacementPostingStore (finish)
open PlacementDepartureSteps (depart movement increase)
open PlacementDepartureGate (allUsed)
open PlacementDepartureStart (Start)
open PlacementDepartureRemoval (AllowedMove)
variable {cost total ctx code : Ptr} {a d : SvmState} {m : Nat}

/-- All predicates through the request use starting accounts, before
the price decision. No success, scratch or error result is assumed. -/
structure Request (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (mask i : Ptr) (ip : Raw) (retained : Ptr) : Prop where
  ready : Ready s p xs len height e true
  allow : Allowed e (rows s p xs).ma (BankWire.message s p xs len) (rest s p xs) mask
  chosen : Chosen s p xs e i ip
  name : Named e (rows s p xs).ma ip
  admitted : Admissible e (rows s p xs) ip (rest s p xs)
  valid : Valid e (BankWire.message s p xs len) (rows s p xs) ip retained

def Reached (s : SvmState) (p len height : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (mask i : Ptr) (ip : Raw) (retained : Ptr) :=
  ∃ t z k b y, Inputs s t z (state z p len xs mask i) p len xs e mask i k b ∧
    prepare p len xs i (base z) (state z p len xs mask i) = .ok () y ∧
    Prepared s (state z p len xs mask i) y p len xs e ip i mask (base z) ∧
    PlacementEntry.run p height s = post s p len xs mask i (base z) retained y

variable (c : Context s p len height xs e rt keys)
    (r : Request s p len height xs e mask i ip retained)
include c r

theorem reached : Reached s p len height xs e mask i ip retained := by
  have input := PlacementRawEntry.input c.h r.ready.1
  obtain ⟨t,op⟩ := (PlacementBankInput.fixed input).iff.mpr r.ready.2.1.2.1
  obtain ⟨svc,calls⟩ := c.calls r.ready t op
  have rd := (PlacementAttemptRoute.first c r.ready op).1
  have answer : e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
      some ((rows s p xs).order.account.key,byte (rows s p xs).order 9) := r.valid.2.1.2.2.2.2.2
  have tail := c.tail r.ready
  have room := c.room
  obtain ⟨v,w,z,hit⟩ :=
    PlacementOutputPath.path c.h r.ready tail room rd svc r.allow r.chosen r.name answer
  have facts := hit.2.2.2
  have agree := calls i ip r.chosen z mask _ _ facts
  obtain ⟨y,pre⟩ :=
    (PlacementSiteGate.decision c.h r.ready tail (by omega) r.chosen facts agree).mpr r.admitted
  have prepared :=
    (PlacementSiteGate.accepted c.h r.ready tail (by omega) r.chosen facts agree pre).2
  exact ⟨t,z,_,_,y,facts,pre,prepared,
    PlacementAttemptRoute.posting c r.ready op r.chosen hit answer r.valid pre⟩

theorem priced (dust : word ip 149 = 0) (fresh : rev (BankWire.message s p xs len) ≠ 0xffffffffffffffff)
    (price : Price (BankWire.message s p xs len) (rows s p xs).risk ip retained cost total) :
    ∃ v z ctx m, Frame s v m ∧ Start s v z p len xs ctx i total e ip ∧
      PlacementEntry.run p height s = finish s p len xs i ctx cost total z := by
  obtain ⟨t,z,k,b,v,facts,pre,prepared,eq⟩ := reached c r
  have room := c.room
  have tail := c.tail r.ready
  obtain ⟨y,m,n,_,_,hi,first,pricing,_,step,_⟩ :=
    PlacementPostingDecision.result c.h r.ready tail r.chosen facts (by omega) r.valid pre prepared
  have amounts := PlacementOutputDecision.amounts
    (PlacementRequestImage.reads c.h r.ready tail r.chosen first).1 (PlaceShape.fits r.valid.1) price
  obtain ⟨start,_,_⟩ := PlacementOutputDecision.commit c.h r.ready tail r.chosen facts room r.allow
    r.admitted pre prepared r.valid pricing hi amounts
  have quote : charge (BankWire.message s p xs len) (rows s p xs).risk ip retained =
      some ((cost.toNat : Int),(total.toNat : Int)) := PlacementCharge.exactQuote.mpr price
  refine ⟨v,_,base z,m,first,start,?_⟩
  rw [eq,step,PlacementPostingDecision.response,ite_eq_left dust,quote,
    PlacementPostingStore.priced,ite_eq_right fresh]
  simp only [Int.toNat_natCast,UInt64.ofNat_toNat]
  rfl

end Program.PlacementAttemptPosting
