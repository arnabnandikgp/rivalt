import PlacementRequestRoute

namespace Program.PlacementRequestTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementChosen (cursor Chosen)
open PlacementBranchStart (buffer)
open PlacementContextData (Inputs)
open MakerClock (ptr stamp)
variable {s t u v z : SvmState} {p len height mask i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {rt : StartRule.Runtime} {keys : Nat → Key} {k : Key} {b : UInt8}
    {ip : Raw} {used : Nat}

open PlacementPositionRoute (request)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs)
open PlacementContext (base state)
open CollectSequence (bind)
variable {ctx slot now prior : Ptr}

open PlacementRequestRoute (Terms)
open PlaceBinding (generation)
open PlacementPackedTrailer (ident rev)

def Header (e : Governance.Env) (order ma ip : Raw) :=
  order.data.take 8 = [110,16,26,69,189,219,27,203] ∧ byte order 8 = 1 ∧
  byte order 106 < 2 ∧ key order 10 = ma.account.key ∧ key order 42 = ip.account.key ∧
  e.derive (PackedRule.pageSeeds ma ip (byte order 106)) = some (order.account.key,byte order 9)

/-- Independent of the scratch state, proposed clock words, page pointer
and the bump returned by the program. -/
def Valid (e : Governance.Env) (msg : Bytes) (y : PlacementBank.Rows) (ip : Raw) (prior : Ptr) :=
  let id := ident msg
  let revision := rev msg
  PlaceShape.Format msg true ∧ Header e y.order y.ma ip ∧
  PackedTarget.Located y.order (id%16) id ∧
  PackedTarget.Accepted y.order (id%16) id (revision == 0) ∧
  PackedPrior.Matches y.order y.exec y.market id revision ∧
  PlaceVector.Ready y.ma true ∧ PlaceTerms.Policy msg ∧
  (TradeDecision.Valid y.status y.risk e.clock.slot e.clock.time ∧
    (PlaceIsolated.Bound y.ma.account.key ip y.exec y.market ∧ generation msg = word ip 129)) ∧
  RouteRule.Valid (msg.drop 28) y.sig y.market y.ma y.exec y.risk y.actor.account.key
    (generation msg) e.clock.slot e.clock.time ∧
  PackedPrior.Prior y.order ip id revision (generation msg) prior.toNat

theorem clock (facts : Inputs s t z u p len xs e mask i k b) (service : rt.find = e.derive) :
    Terms s p len xs ip rt (u.readU64 (ptr t)) (u.readU64 (ptr t+32)) prior ↔
      Valid e (BankWire.message s p xs len) (rows s p xs) ip prior := by
  simp only [Terms,PackedApproval.Request,PackedIdentity.Bound,PlaceBinding.Route,
    service,facts.clock.slot,facts.clock.now]
  rfl

variable {msg : Bytes} {y : PlacementBank.Rows}
variable (ok : Valid e msg y ip prior)
include ok

theorem reservation :
    (rev msg = 0 → Wire.read ip.data 145 4 < 32 ∧ prior = word ip 137) ∧
    (rev msg ≠ 0 → prior.toNat + (PackedRule.claim y.order ((ident msg)%16).toNat).held =
      (word ip 137).toNat) := by
  have priorEq := ok.2.2.2.2.2.2.2.2.2
  unfold PackedPrior.Prior at priorEq
  constructor
  · intro zero
    simp only [zero,↓reduceIte] at priorEq
    exact ⟨priorEq.1,UInt64.toNat_inj.mp priorEq.2⟩
  · intro live
    simp only [live,↓reduceIte] at priorEq
    exact priorEq.2

theorem identity (width : ip.data.length = 157) (listed : y.market.data.length = 83)
    (named : PlacementPositionRule.Named e y.ma ip) :
    (e.derive [[105,115,111],Governance.asBytes y.ma.account.key,
      Governance.field y.market 42 4,Governance.field ip 42 2]).map Prod.fst = some ip.account.key ∧
    generation msg = word ip 129 ∧ generation msg ≠ 0 := by
  have matched := ok.2.2.2.2.2.2.2.1.2
  unfold PlacementPositionRule.Named at named
  rw [PlacementPositionRule.sameMarket width listed matched.1] at named
  have route := ok.2.2.2.2.2.2.2.2.1
  have pos : 0 < (generation msg).toNat := route.2.2.1.2.2.2.1
  refine ⟨named,matched.2,?_⟩
  intro zero
  rw [zero,UInt64.toNat_zero] at pos
  omega

end Program.PlacementRequestTerms
