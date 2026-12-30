import ReleaseFlow

namespace Program.ReleaseFlowMember
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseRoute ReleaseBranch TickPath
variable {s t u v y : SvmState} {ctx n left right seq rev : Ptr} {o m p l pool ledger : Raw} {x : Row}
    {b : Slots} {z : Plan} {mode : Mode} {keys : RiskWire.Keys} {out : Cross.Stage}
    {change : Venue.Tick.Change} {a dest : Site} {cap : Ptr}

open WideMemory ReleaseFlow

theorem member {w : Site} {m : Ptr}
    (src : TickBody.Input s w.p m w.loc.offset w.raw w.x) (le : t.stackSp.toNat ≤ s.stackSp.toNat)
    (room : 224 ≤ t.stackSp.toNat)
    (page : ∀ j : Ptr, w.p.toNat ≤ j.toNat → j.toNat < w.p.toNat+4393 → t.mem j = s.mem j)
    (eq : ∀ j : Ptr, m.toNat ≤ j.toNat → j.toNat < m.toNat+83 → t.mem j = s.mem j) :
    TickBody.Input t w.p m w.loc.offset w.raw w.x := by
  have lim := w.p.toNat_lt
  have sep := src.sep
  have lo := src.lo
  have sz := src.size
  have wide (i : Nat) (bound : i ≤ 59) : value t (m+UInt64.ofNat i) = value s (m+UInt64.ofNat i) := by
    have pos := TickMemberFrame.upper m (by omega) i (by omega)
    exact unchanged (by unfold WideMemory.Fits;omega) (fun j ge lt => eq j (by omega) (by omega))
  have first : (m+10).toNat = m.toNat+10 := TickMemberFrame.upper m (by omega) 10 (by decide)
  have last : (m+75).toNat = m.toNat+75 := TickMemberFrame.upper m (by omega) 75 (by decide)
  have read : t.readU64 (m+75) = s.readU64 (m+75) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => eq j (by omega) (by omega))
  exact ⟨FundEvent.move src.data (fun j ge lt => page j ge (by omega)),sz,room,by omega,sep,src.off,
    Eq.trans (eq (m+10) (by omega) (by omega)) src.index,⟨(wide 27 (by decide)).trans src.member.qty,
    (wide 43 (by decide)).trans src.member.weight,(wide 59 (by decide)).trans src.member.cash⟩,
    by rw [read];exact src.whole,src.limits⟩

theorem record (fr : Frame s t b ctx mode) (rec : TickRecord.Record s ctx (AccountView.dataPtr b.record) z.record)
    (low : (AccountView.dataPtr b.pos).toNat+157 ≤ (AccountView.dataPtr b.record).toNat)
    (high : (AccountView.dataPtr b.record).toNat+124 ≤ (AccountView.dataPtr b.ledger).toNat) :
    TickRecord.Record t ctx (AccountView.dataPtr b.record) z.record := by
  have sz := rec.size
  exact ⟨FundEvent.move rec.image (fun j ge lt => fr.after j (by omega) (by omega)),sz,rec.sep⟩

open ReleaseFlow
variable (h : Input s b ctx z mode o m p l keys x) (fr : Frame s t b ctx mode)
include h fr

theorem region : ctx.toNat+432 ≤ (AccountView.dataPtr b.pos).toNat ∧
    ctx.toNat+432 ≤ 2^64 ∧ t.stackSp.toNat ≤ ctx.toNat := by
  have low := h.scratch
  have first := h.headers.firstEnd
  have mid := h.cash.sep
  have lim := (AccountView.dataPtr b.pos).toNat_lt
  have depth := fr.depth
  have start := h.below
  exact ⟨by omega,by omega,by omega⟩

theorem word (i : Nat) (start : 240 ≤ i) (last : i+8 ≤ 432) :
    t.readU64 (ctx+UInt64.ofNat i) = s.readU64 (ctx+UInt64.ofNat i) := by
  obtain ⟨hi,lim,_⟩ := region h fr
  have eq : (ctx+UInt64.ofNat i).toNat = ctx.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.before j (by omega) (by omega))

end Program.ReleaseFlowMember
