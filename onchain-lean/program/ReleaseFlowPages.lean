import ReleaseFlowMember

namespace Program.ReleaseFlowPages
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

open ReleaseFlow ReleaseFlowMember
variable (h : Input s b ctx z (.indexed a dest cap) o m p l keys x)
    (fr : Frame s t b ctx (.indexed a dest cap))
include h fr

theorem pair (src : TickHandoff.Pair s a dest (ctx+240) (ctx+328)) :
    TickHandoff.Pair t a dest (ctx+240) (ctx+328) := by
  obtain ⟨hi,lim,_⟩ := region h fr
  have old : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have new : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have room := fr.room
  change 240+704 < _ at room
  obtain ⟨_,_,_,lo,high,_⟩ := h.members
  refine ⟨src.pages,member src.old fr.depth (by omega) ?_
    (fun j ge lt => fr.before j (by omega) (by omega)),member src.dest fr.depth (by omega) ?_
    (fun j ge lt => fr.before j (by omega) (by omega)),by omega,src.sep⟩
  · intro j ge lt
    exact fr.pages j (by omega) (fun q sep _ => by have := sep.1;omega)
  · intro j ge lt
    exact fr.pages j (by omega) (fun q sep _ => by have := sep.2;omega)

theorem dispatch (src : TickDispatch.Input s ctx (AccountView.dataPtr b.layout) cap a dest) :
    TickDispatch.Input t ctx (AccountView.dataPtr b.layout) cap a dest := by
  obtain ⟨hi,lim,_⟩ := region h fr
  have new : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have low := h.capLo
  have high := h.capHi
  have bound := h.ledger
  have top := (AccountView.dataPtr b.ledger).toNat_lt
  have le := fr.depth
  have start := src.low
  refine ⟨pair h fr src.pair,Eq.trans (fr.before (ctx+328) (by omega) (by omega)) src.tag,
    (ReleaseFlowMember.word h fr 416 (by decide) (by decide)).trans src.fromPtr,
    (ReleaseFlowMember.word h fr 424 (by decide) (by decide)).trans src.toPtr,
    src.fromRoom,src.toRoom,?_,by omega,src.high⟩
  exact Eq.trans (MemBytes.readU64_of_mem_eq (by omega)
    (fun j ge lt => fr.after j (by omega) (by omega))) src.value

theorem advance : (Mode.indexed a dest cap).Input t b ctx z := by
  obtain ⟨hi,lim,_⟩ := region h fr
  have old : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have new : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have room := fr.room
  change 240+704 < _ at room
  obtain ⟨o1,o2,o3,lo,high,src⟩ := h.members
  have r := src.migrate
  refine ⟨o1,o2,o3,lo,high,⟨r.context,dispatch h fr r.program,
    ⟨record fr r.live.recData h.record h.ledger,r.live.beforeA,r.live.beforeB,?_⟩,?_⟩,
    by omega,src.order,?_,src.domain⟩
  · exact FundEvent.move r.live.prefixBytes (fun j ge lt => fr.before j (by omega)
      (by rw [TickLocationImage.length] at lt;omega))
  · have gen : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
      TickMemberFrame.upper _ (by omega) 19 (by decide)
    have same : t.readU64 (ctx+240+19) = s.readU64 (ctx+240+19) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.before j (by omega) (by omega))
    rw [same,r.generation]
  · exact FundEvent.move src.old (fun j ge lt => fr.before j (by omega)
      (by rw [TickLocationImage.length] at lt;omega))

end Program.ReleaseFlowPages
