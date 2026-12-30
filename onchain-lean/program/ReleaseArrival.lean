import ReleaseNext

namespace Program.ReleaseArrival
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseRoute ReleaseBranch ReleasePayment
variable {s t u v y post : SvmState} {ctx n left right seq rev i width : Ptr} {b : Slots}
    {mode : Mode} {out : Cross.Stage} {change : Venue.Tick.Change} {ledger : Raw}
    {ix : Bytes} {specs : List SerializedAccSpec}

open ReleaseRequest
variable {w : Book} {res : List Raw × List Bytes}
open ReleaseNext

structure Step (u t : SvmState) (b : Slots) (ctx left : Ptr) (w : Book) : Prop where
  op : ReleaseBalance.after b ctx left u =
    if word w.record 108 = 0xffffffffffffffff then .err 6010 t else .ok () t
  quiet : traceOf t = traceOf u
  keep : ∀ j : Ptr, ctx.toNat+432 ≤ j.toNat → t.mem j = u.mem j

theorem arrival (data : Input u b ctx width w) (go : TickAfter.held w.p = true)
    (made : build b ctx left width u = .ok () t) (onPage : ReleaseNext.onPage w)
    (dst : Visit t b ctx left width w) : ∃ v, Step u v b ctx left w := by
  obtain ⟨k,raw,used,vis,sel,sz,window,accept⟩ := dst.page
  obtain ⟨acc,v,_,_,fr,hit⟩ := TickVisit.found vis sel sz window
  have page := (hit (AccountView.dataPtr acc) v).mpr ⟨accept,rfl,rfl⟩
  have tag : (TickMemberTag.tag w.x.leg (TickMemberRead.orders w.p) == 1) = true :=
    beq_iff_eq.mpr ((TickMemberTag.indexed ..).mpr onPage)
  let y := v.writeU64 (ctx+424) (AccountView.dataPtr acc)
  have low := vis.view.lo
  have sep := data.data.sep
  have endAt := data.data.endRec
  have ptr : (ctx+424).toNat = ctx.toNat+424 := u64_add_ofNat_toNat_noWrap (k := 424) (by omega)
  obtain ⟨quiet,stable⟩ := constructed data made
  have same (j : Ptr) (ge : ctx.toNat+432 ≤ j.toNat) : y.mem j = u.mem j :=
    (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
      ((fr.keep j (by omega) (by omega)).trans (stable _ ge))
  have recData := FundEvent.move data.record (t := y) (fun j ge _ => same j (by omega))
  have read : y.readU64 (AccountView.dataPtr b.record+108) = word w.record 108 :=
    OwnerRead.wordAt recData 108 (by rw [data.size];decide)
  refine ⟨y,?_,fr.trace.trans quiet,same⟩
  have saved : storeU64 ctx 424 (AccountView.dataPtr acc) v = .ok () y := rfl
  rw [ReleaseBalance.after,TickAfter.finish data.data go made,tag,TickAfter.page,ite_eq_left rfl,
    CollectSequence.bind page,CollectSequence.bind saved]
  simp only [TickAfter.revision,read]

theorem next (h : Resolved w) (data : Input u b ctx width w) (pay : w.amount n left right)
    (go : TickAfter.held w.p = true) (dst : Destination u b ctx left width w) :
    ∃ v, Step u v b ctx left w := by
  obtain ⟨t,op⟩ := created h data pay dst
  by_cases yes : onPage w
  · exact arrival data go op yes (dst.lookup yes t op)
  have no : TickMemberRead.orders w.p = true ∨ w.x.leg.q = 0 := by unfold onPage at yes;grind
  have read : u.readU64 (AccountView.dataPtr b.record+108) = word w.record 108 :=
    OwnerRead.wordAt data.record 108 (by rw [data.size];decide)
  obtain ⟨quiet,keep⟩ := constructed data op
  refine ⟨t,?_,quiet,keep⟩
  rw [ReleaseBalance.after,TickAfter.noPage data.data go op no,read]

end Program.ReleaseArrival
