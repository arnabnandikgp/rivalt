import PlacementIndividualPriceRead

namespace Program.PlacementIndividualPrice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementIndividualCallback (Input)
open PlacementIndividualFrame (Layout)
open PlacementIndividualLink (Environment Linked selected marketId)
open PlacementIndividualApproval (request)
open PlacementIndividualRequest (Terms)
open PlacementCrossResult (Output Allowed)
open PlaceIndex (count)
variable {s t v : SvmState} {p len a b x r d u k q dest aux slot now prior target : Ptr}
    {book : Book} {msg : Bytes} {signing market rec risk st row : Raw} {actor : Key}
    {bump : UInt8} {rt : StartRule.Runtime} {i n : Nat} {mid : UInt32}
open CollectSequence (bind refused)
open PlacementMarketRead (Footprint)
open PlacementCrossQuote (quote)
open PlacementIndividualPriceRead (space original source)

def post (ctx ma ix snap prior : Ptr) (next : Ptr → Ptr → Ptr → Ptr → SolanaM Unit) :
    SolanaM Unit := do
  let used ← loadU64 ctx 32
  let slot ← inputAddr (PlacementInsert.ptr ma (← loadU64 ctx 80)) 96
  let cash ← loadU64 ma 83
  let aggregate ← loadU64 ma 91
  let total ← PlacementMarkets.price ctx slot ix snap cash prior
  next used slot aggregate total

variable (c : Input s rt p len a b x book.p r d u k q dest aux bump msg
    signing market book.m rec risk st row actor)
    (env : Environment s book market)
    (loc : Layout book p a b x r d q signing market risk)
include c env loc

/-- In both pricing outcomes the used witness mask is the one read
before pricing. On approval only the actual total goes to the writer. -/
theorem run
    (op : request p len q k dest aux a b x book.p r d u slot now book.ctx bump s = .ok prior t)
    (next : Ptr → Ptr → Ptr → Ptr → SolanaM Unit) :
    ∃ i v, Output book s t (selected book market) (marketId market) i ∧
      Footprint t v book.ctx ∧
      post book.ctx book.p p d prior next t =
        match quote book (selected book market) (marketId market) msg risk (word book.m 83) prior with
        | none => .err 6012 v
        | some (_,total) => next (t.readU64 (book.ctx+32)) (PlacementMarketMove.slot book.p i)
            (word book.m 91) (UInt64.ofNat total.toNat) v := by
  obtain ⟨terms,run⟩ := (PlacementIndividualApproval.check c env loc).mp op
  obtain ⟨⟨_,link,ok,_⟩,_,effect⟩ := PlacementIndividualApproval.committed c env loc op
  have h := PlacementIndividualLink.input c env link
  have room : 192 ≤ t.stackSp.toNat := by
    have := space h ok effect
    have := env.space
    omega
  obtain ⟨i,v,out,addr,fr,price⟩ := PlacementCrossQuote.price h run (source c env loc terms)
    room (word book.m 83) prior
  have cash : loadU64 book.p 83 t = .ok (word book.m 83) t := original h ok out 83 (by decide)
  have aggregate : loadU64 book.p 91 t = .ok (word book.m 91) t := original h ok out 91 (by decide)
  refine ⟨i,v,out,fr,?_⟩
  rw [post,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),bind addr,bind cash,
    bind aggregate]
  cases eq : quote book (selected book market) (marketId market) msg risk (word book.m 83) prior with
  | none =>
    rw [eq] at price
    rw [refused price]
  | some pair =>
    obtain ⟨charge,total⟩ := pair
    rw [eq] at price
    rw [bind price]

end Program.PlacementIndividualPrice
