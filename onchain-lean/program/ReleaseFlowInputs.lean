import ReleaseFlowPages

namespace Program.ReleaseFlowInputs
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

open ReleaseFlow ReleaseFlowMember

theorem branch (h : Input s b ctx z mode o m p l keys x) (fr : Frame s t b ctx mode) :
    mode.Input t b ctx z := by
  cases mode with
  | indexed => exact ReleaseFlowPages.advance h fr
  | inactive =>
    obtain ⟨hi,lim,_⟩ := region h fr
    have old : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
    have new : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
    have src : ReleaseInactive.Input s ctx (AccountView.dataPtr b.record)
        z.domain z.layout z.record z.x z.y z.orders := h.members
    have room := fr.room
    change 240+256 < _ at room
    have eq : t.readU8 (ctx+240) = s.readU8 (ctx+240) := fr.before _ (by omega) (by omega)
    have lo := src.lo
    have le := fr.depth
    exact ⟨src.link,src.pending,src.flat,record fr src.data h.record h.ledger,
      FundEvent.move src.member (fun j ge lt => fr.before j (by omega)
        (by rw [ReleaseInactive.length] at lt;omega)),src.domain,by omega,
      by rw [ReleaseChanged.present,eq];exact src.old,by omega,src.order⟩

open ReleaseFlow
variable (h : Input s b ctx z mode o m p l keys x) (fr : Frame s t b ctx mode)
include h fr

theorem headers : OwnerPay.Headers t b.margin b.pos m (settledPosition p x)
    (UInt64.ofNat z.e.clock.slot) 0 := by
  have hdr := h.headers
  have lo := h.scratch
  have first := hdr.firstEnd
  have mid := hdr.middle
  have second := hdr.secondEnd
  have le := fr.depth
  have high := hdr.below
  have room := fr.room
  have carry {q : Ptr} {k : Key} (addr : Address.Stored s q k)
      (ge : ctx.toNat+240 ≤ q.toNat) (lt : q.toNat+32 ≤ (AccountView.dataPtr b.pos).toNat) :
      Address.Stored t q k := by
    have above := addr.above
    refine ⟨by omega,FundEvent.move addr.bytes ?_⟩
    intro j ge lt
    rw [width] at lt
    exact fr.before j (by omega) (by omega)
  exact ⟨by omega,by omega,fr.align,hdr.clock.trans fr.clock.symm,carry hdr.first (by omega) (by omega),
    carry hdr.second (by omega) second,first,mid,second⟩

theorem carry {st : Cross.Stage} (r : RowPost s t b ctx z p l keys x st out) :
    ReleaseCarry.Input t b ctx z mode o m (settledPosition p x) l (ReleasePayment.credit x).atoms.toNat := by
  obtain ⟨hi,lim,depth⟩ := region h fr
  have low := h.scratch
  have first := h.headers.firstEnd
  have ms := h.cash.ms
  have sep := h.cash.sep
  have pos := h.record
  have last := h.ledger
  have charge : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  have new : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  exact ⟨branch h fr,⟨⟨FundEvent.move h.cash.margin (fun j ge lt => fr.before j (by omega) (by omega)),
    r.position,ms,ReleaseSlot.size h.cash.ps x,sep⟩,r.ledger,headers h fr,h.owner,by omega,by omega⟩,
    ⟨by omega,by omega,by omega,pos,last⟩,fr.room⟩

end Program.ReleaseFlowInputs
