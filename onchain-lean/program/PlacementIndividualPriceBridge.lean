import PlacementIndividualPrice
import PlacementIndividualPriceLayout
import PlacementIndividualBook

namespace Program.PlacementIndividualPriceBridge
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
open PlacementCrossSelected (raw)
open PlacementMarketRead (Footprint)
open Governance (asBytes)

structure Prepared (s v : SvmState) (book : Book) (p r d k q x : Ptr)
    (msg : Bytes) (rec risk row : Raw) (actor : Key) (market : Raw) (i : Nat) : Prop where
  booking : PlacementIndividualBook.Input v book.p r i book.m rec
    (raw book (selected book market) (marketId market))
  order : FundBuffer.Source v q row.data
  width : row.data.length = 390
  sources : PlaceWritten.Sources v q k (r+10) x p book.m.account.key (key rec 10) actor msg
  owner : k.toNat+32 ≤ book.p.toNat
  signer : x.toNat+32 ≤ book.p.toNat
  after : r.toNat+124 ≤ q.toNat
  snapshot : BytesAt v d risk.data
  depth : 344 ≤ v.stackSp.toNat
  above : 0x400000000 ≤ q.toNat
  trace : traceOf v = traceOf s
  keep : ∀ j : Ptr, 0x400000000 ≤ j.toNat →
    (j.toNat < book.p.toNat ∨ book.p.toNat+1698 ≤ j.toNat) → v.mem j = s.mem j

theorem keep (hi : book.ctx.toNat+256 ≤ 0x400000000) (out : Output book s t target mid i)
    (fr : Footprint t v book.ctx) (j : Ptr) (ge : 0x400000000 ≤ j.toNat)
    (apart : j.toNat < book.p.toNat ∨ book.p.toNat+1698 ≤ j.toNat) :
    v.mem j = s.mem j := by
  have := PlacementCrossFrame.pos hi
  exact (fr.keep j (by omega)).trans (out.keep j (by omega) apart)

theorem keyImage {z : Ptr} {name : Key} (hi : book.ctx.toNat+256 ≤ 0x400000000)
    (out : Output book s t target mid i) (fr : Footprint t v book.ctx)
    (im : AccountImage.KeyAt s z name) (lo : 0x400000000 ≤ z.toNat)
    (bound : z.toNat+32 ≤ book.p.toNat) :
    BytesAt v z (asBytes name) := by
  have := book.p.toNat_lt
  have bytes : BytesAt s z (asBytes name) := ⟨by rw [asBytes,width];omega,im⟩
  apply FundEvent.move bytes
  intro j ge lt
  rw [asBytes,width] at lt
  exact keep hi out fr j (by omega) (.inl (by omega))

variable (c : Input s rt p len a b x book.p r d u k q dest aux bump msg
    signing market book.m rec risk st row actor)
    (env : Environment s book market)
    (loc : Layout book p a b x r d q signing market risk)
include c env loc

/-- Both outcomes of pricing have the same input frame. On the approval
path the writer can use the original keys, message and destination while
booking uses the actual slot selected or created by preparation. -/
theorem ready (layout : PlacementIndividualPriceLayout.Layout p book.p r k q)
    (room : 4400 ≤ s.stackSp.toNat)
    (op : request p len q k dest aux a b x book.p r d u slot now book.ctx bump s = .ok prior t)
    (out : Output book s t (selected book market) (marketId market) i)
    (fr : Footprint t v book.ctx) :
    Prepared s v book p r d k q x msg rec risk row actor market i := by
  obtain ⟨⟨_,link,ok,_⟩,_⟩ := PlacementIndividualApproval.committed c env loc op
  have h := PlacementIndividualLink.input c env link
  have high := env.high
  have low := env.room.low
  have pos := PlacementCrossFrame.pos high
  have atI := env.room.pos i (Nat.le_of_lt out.small)
  have start := env.site.view.lo
  have level := out.level
  have used := PlacementIndividualPriceRead.space h ok out
  have lower := fr.lower
  have upper := fr.upper
  have depth : 344 ≤ v.stackSp.toNat := by omega
  have record := loc.record
  have order := loc.order
  have message := loc.message
  have gap := layout.after
  have owner := layout.owner
  have signer := loc.signer.2
  have later {z : Ptr} {bs : Bytes} (im : BytesAt s z bs) (lo : book.p.toNat+1698 ≤ z.toNat) :
      BytesAt v z bs := FundEvent.move im (fun j ge _ => keep high out fr j (by omega) (.inr (by omega)))
  have stored := later c.h.execution record
  obtain ⟨im,len⟩ := PlacementCrossSelected.selected h out ok.2
  have margin := PlacementIndividualHeader.preserved h ok out
  have addr : (r+10).toNat = r.toNat+10 :=
    u64_add_ofNat_toNat_noWrap (k:=10) (by have := q.toNat_lt;omega)
  have fin : BytesAt v (r+10) (asBytes (key rec 10)) :=
    ⟨by rw [asBytes,width];have := q.toNat_lt;omega,
      AccountImage.asKey stored 10 (by rw [c.rl];decide)⟩
  refine ⟨⟨FundEvent.move margin (fun j ge _ => fr.keep j (by omega)),stored,
    FundEvent.move im (fun j ge _ => fr.keep j (by omega)),c.ml,c.rl,len,out.small,env.room,
    record,by omega,by omega⟩,⟨later c.order order,by omega⟩,c.ol,
    ⟨keyImage high out fr c.name layout.low owner,fin,
      keyImage high out fr c.h.actorKey loc.signer.1 signer,later c.im message,
      by omega,by omega,by omega,layout.tail⟩,owner,signer,gap,?_,depth,by omega,
    fr.trace.trans out.trace,keep high out fr⟩
  obtain ⟨lo,bound⟩ := loc.snapshot
  exact FundEvent.move c.h.oracle (fun j ge lt => keep high out fr j (by omega) (.inl (by omega)))

end Program.PlacementIndividualPriceBridge
