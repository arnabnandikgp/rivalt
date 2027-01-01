import PlacementIndividualFrame

namespace Program.PlacementIndividualLink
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

def marketId (market : Raw) := UInt32.ofNat (Wire.read market.data 42 4)

def selected (book : Book) (market : Raw) :=
  search book.m (marketId market).toNat (count book.m)

def Linked (book : Book) (rec market : Raw) :=
  key rec 10 = book.m.account.key ∧ byte rec 81 = 0 ∧ byte market 46 = 1 ∧ count book.m ≤ 16

structure Environment (s : SvmState) (book : Book) (market : Raw) : Prop where
  site : CollectSite.Site s book.ctx book.p book.e book.c book.m book.xs []
  zero : s.readU64 (book.ctx+16) = 0
  high : book.ctx.toNat+256 ≤ 0x400000000
  room : PlacementMarketMove.Room book.p
  space : 3840 ≤ s.stackSp.toNat
  map : ∀ i < count book.m, i < 16 → selected book market ≠ ordinal i →
    ∀ v, Built book (selected book market) s i v → PlacementCrossSnapshot.Mapped book v i

variable (c : Input s rt p len a b x book.p r d u k q dest aux bump msg
    signing market book.m rec risk st row actor)
include c

theorem necessary (run : PlacementMarkets.prepare book.ctx book.p k r b s = .ok gen t) :
    Linked book rec market := by
  have len := c.rl
  have ml := c.ll
  have size := c.ml
  have link := AccountImage.keyEq (AccountImage.asKey c.h.execution 10 (by omega)) c.name
  have idx := AccountImage.asByte c.h.execution 81 (by omega)
  have eligible := AccountImage.asByte c.h.listed 46 (by omega)
  have cap : (s.readU32 (book.p+150)).toNat = count book.m := read32 c.h.parent 150 (by omega)
  rw [PlacementMarkets.prepare,bind_ok_iff,OwnerContext.one] at run
  obtain ⟨v,pair,step⟩ := run
  obtain ⟨eq,same⟩ := (requireKeyEq_ok_iff ..).mp pair
  subst v
  rw [bind (RouteRule.byteLoad ..),bind (RouteRule.byteLoad ..),bind_ok_iff,OwnerContext.one] at step
  obtain ⟨w,gate,rest⟩ := step
  rw [require_ok_iff,Bool.and_eq_true,beq_iff_eq,beq_iff_eq] at gate
  obtain ⟨⟨one,two⟩,same⟩ := gate
  subst w
  rw [bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨_,limit,_⟩ := rest
  rw [require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le,UInt32.toNat_toUInt64,cap] at limit
  exact ⟨link.mp eq,idx.symm.trans one,eligible.symm.trans two,limit.1⟩

theorem input (env : Environment s book market) (yes : Linked book rec market) :
    PlacementCrossPrepare.Input book s k r b (selected book market) (marketId market) := by
  have len := c.rl
  have ml := c.ll
  have link := AccountImage.keyEq (AccountImage.asKey c.h.execution 10 (by omega)) c.name
  obtain ⟨eq,free,enabled,cap⟩ := yes
  have space := env.space
  refine ⟨link.mpr eq,(AccountImage.asByte c.h.execution 81 (by omega)).trans free,
    (AccountImage.asByte c.h.listed 46 (by omega)).trans enabled,?_,
    PlacementCrossPrepare.last _ _ cap,env.room,env.site,env.zero,cap,env.high,by omega,
    fun i lt => env.map i lt (by omega)⟩
  rw [marketId,← read32 c.h.listed 42 (by omega),UInt32.ofNat_toNat]
  rfl

end Program.PlacementIndividualLink
