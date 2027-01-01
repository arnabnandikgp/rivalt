import PlacementIndividualLink

namespace Program.PlacementIndividualApproval
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceBinding (Route generation)
open CrossApproval (revision)
open IndividualIdentity (Identified seeds)
open IndividualPrior (Matches Prior)
open PackedBytes (atOffset)
open AccountImage (KeyAt)
open CollectSequence (bind)
open RouteAccepted (Images)
variable {s t : SvmState} {p len a b x m r d u k q dest aux slot now out gen : Ptr}
    {msg : Bytes} {signing market ma rec risk st row : Raw} {actor address : Key}
    {bump : UInt8} {rt : StartRule.Runtime} {prepare : SolanaM Ptr}

open PlacementIndividualPrefix (Kept)

open PlacementIndividualCallback (Input read checked)

open CollectRows (Book)
open PlacementCrossFinish (Index posted)
open PlacementCrossResult (Output Allowed)
open PlacementIndividualPrefix (header)
open PlaceIndex (count)
variable {book : Book} {v w : SvmState} {i : Nat} {target : Ptr} {mid : UInt32}

open PlacementIndividualFrame (Layout)
open PlacementIndividualRequest (Terms)
open PlacementCrossPrepare (search)
open PlacementCrossVisit (ordinal)
open PlacementCrossPrefix (Built)

open PlacementIndividualLink (Environment Linked selected marketId)

def request (p len q k dest aux a b x m r d u slot now ctx : Ptr) (bump : UInt8) :=
  CrossRequest.checkWith p len q k dest aux a b x m r d slot now bump
    (PlacementIndividualCallback.read u d slot now (PlacementMarkets.prepare ctx m k r b))

def Accept (book : Book) (rt : StartRule.Runtime) (msg : Bytes)
    (signing market rec risk st row : Raw) (actor : Key) (slot now out : Ptr) :=
  Terms rt msg signing market book.m rec risk st row actor slot now out ∧
  Linked book rec market ∧ Allowed book (selected book market) ∧
  (generation msg).toNat = PlacementCrossFinish.generation book (selected book market)

variable (c : Input s rt p len a b x book.p r d u k q dest aux bump msg
    signing market book.m rec risk st row actor)
    (env : Environment s book market)
    (loc : Layout book p a b x r d q signing market risk)
include c env loc

theorem check :
    request p len q k dest aux a b x book.p r d u slot now book.ctx bump s = .ok out t ↔
      Terms rt msg signing market book.m rec risk st row actor slot now out ∧
      PlacementMarkets.prepare book.ctx book.p k r b s = .ok (generation msg) t := by
  unfold request
  apply PlacementIndividualRequest.check c
  intro g v run
  have h := PlacementIndividualLink.input c env (PlacementIndividualLink.necessary c run)
  exact PlacementIndividualFrame.prepared c h loc run

theorem committed (op : request p len q k dest aux a b x book.p r d u slot now book.ctx bump s =
    .ok out t) :
    Accept book rt msg signing market rec risk st row actor slot now out ∧
    ∃ i, Output book s t (selected book market) (marketId market) i := by
  obtain ⟨terms,run⟩ := (check c env loc).mp op
  have link := PlacementIndividualLink.necessary c run
  obtain ⟨allowed,eq,output⟩ :=
    PlacementCrossResult.committed (PlacementIndividualLink.input c env link) run
  exact ⟨⟨terms,link,allowed,eq⟩,output⟩

theorem decision :
    (∃ t, request p len q k dest aux a b x book.p r d u slot now book.ctx bump s = .ok out t) ↔
    Accept book rt msg signing market rec risk st row actor slot now out := by
  constructor
  · rintro ⟨v,ok⟩
    exact (committed c env loc ok).1
  · rintro ⟨terms,link,allowed,eq⟩
    obtain ⟨v,run,_⟩ := PlacementCrossResult.complete (PlacementIndividualLink.input c env link) allowed
    rw [← eq,UInt64.ofNat_toNat] at run
    exact ⟨v,(check c env loc).mpr ⟨terms,run⟩⟩

end Program.PlacementIndividualApproval
