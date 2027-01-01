import PlacementSiblingResult

namespace Program.PlacementAttemptRoute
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

variable (c : Context s p len height xs e rt keys) (ready : Ready s p xs len height e true)
    (fixed : headers p len xs s = .ok () t)
include c ready fixed

theorem first :
    Read s t e ∧ PlacementEntry.run p height s = branch p len xs true (ptr t) (stamp t) := by
  have input := PlacementRawEntry.input c.h ready.1
  have fr := (PlacementBankInput.fixed input).frame t fixed
  have rd := PlacementBankClock.read c.clock input.low fr
  have images := PlacementBankInput.images input
  have eq := PlacementAccess.checked input.wire input.low input.many ready.2.1.1 fixed
    (after images.ma fr).bytes images.maSize height
  rw [(PlacementAccess.policy ..).mpr ready.2.1.2.2] at eq
  exact ⟨rd,eq.trans (PlacementBankOrder.enter input fr ready.2.2 rd)⟩

theorem next (chosen : Chosen s p xs e i ip)
    (hit : Located s t v w z p len xs e mask i k b) :
    PlacementEntry.run p height s =
      request s (stamp t) p len (ptr t) xs mask i (base z) b (state z p len xs mask i) := by
  obtain ⟨rd,entry⟩ := first c ready fixed
  obtain ⟨op,addr,find,_⟩ := hit
  have room := c.room
  have fr := (PlacementPackedDecision.decision c.h ready rd.frame (by omega)
    (c.tail ready) (c.calls ready t fixed).1.legacy).2 v op
  have start : branch p len xs true (ptr t) (stamp t) =
      PlacementPackedEntry.next s (stamp t) p len (ptr t) xs mask v := by
    have decode := PlacementBranchStart.decode c.h.bank ready.2.1.1 rd.frame
    rw [PlacementPackedEntry.parts,bind decode,bind (PlacementBranchStart.allocated (stamp t))]
    exact bind op _
  rw [entry,start,PlacementPositionRoute.selected c.h ready (c.tail ready) fr chosen,bind addr,
    PlacementPositionRoute.start,bind find,bind (PlacementContext.allocated z p len xs mask i)]

theorem posting (chosen : Chosen s p xs e i ip)
    (hit : Located s t v w z p len xs e mask i k b)
    (answer : e.derive (PackedRule.pageSeeds (rows s p xs).ma ip (byte (rows s p xs).order 106)) =
      some (k,b))
    (ok : Valid e (BankWire.message s p xs len) (rows s p xs) ip retained)
    (pre : prepare p len xs i (base z) (state z p len xs mask i) = .ok () y) :
    PlacementEntry.run p height s = post s p len xs mask i (base z) retained y := by
  have facts := hit.2.2.2
  have room := c.room
  have stable := PlacementTickStable.stable (t:=t) c.h ready (c.tail ready) (by omega)
  have checked := (PlacementRequestRoute.atClock c.h ready (c.tail ready) chosen facts
    c.service answer (stable i ip chosen z mask k b facts)).mpr
      ⟨(PlacementRequestTerms.clock facts c.service).mpr ok,pre⟩
  rw [next c ready fixed chosen hit,PlacementRequestRoute.parts,bind checked]

end Program.PlacementAttemptRoute
