import TickPath

namespace Program.TickHandoff
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage WideMemory TickCell
open TickPatch TickPath

/-! Derive arrival's inputs from the original two page views and the
actual departure. No intermediate page or member is supplied by a caller. -/
structure Pair (s : SvmState) (a b : Site) (m n : Ptr) : Prop where
  pages : Pages a b
  old : TickBody.Input s a.p m a.loc.offset a.raw a.x
  dest : TickBody.Input s b.p n b.loc.offset b.raw b.x
  stack : 448 ≤ s.stackSp.toNat
  sep : n.toNat+83 ≤ a.p.toNat

variable {s t : SvmState} {a b : Site} {m n : Ptr} {c : Venue.Tick.Cell}

theorem outsidePage {p j : Ptr} {i : Nat} (lay : TickCounter.Layout p i)
    (out : ¬ inSpanNat p 4393 j) : outside p i j := by
  obtain ⟨_,_,_,_,_⟩ := lay
  unfold outside inSpanNat
  unfold inSpanNat at out
  omega

theorem member (h : Pair s a b m n) (post : TickDeparture.Post s t a.p a.loc a.raw c) :
    t.readU8 (n+10) = s.readU8 (n+10) ∧ TickMemberActive.Fields t n b.x ∧
      t.readU64 (n+75) = s.readU64 (n+75) := by
  have lo := h.dest.lo
  have sep := h.sep
  have lay := TickCounter.layout h.old.data h.old.size h.old.off
  have top := lay.endAt
  have eq (j : Ptr) (ge : n.toNat ≤ j.toNat) (lt : j.toNat < n.toNat+83) :
      t.mem j = s.mem j := post.keep j (by omega) (outsidePage lay (by unfold inSpanNat;omega))
  have wide (i : Nat) (bound : i ≤ 59) : value t (n+UInt64.ofNat i) = value s (n+UInt64.ofNat i) := by
    have pos := TickMemberFrame.upper n (by omega) i (by omega)
    exact unchanged (by unfold WideMemory.Fits;omega) (fun j ge lt => eq j (by omega) (by omega))
  have first : (n+10).toNat = n.toNat+10 := TickMemberFrame.upper n (by omega) 10 (by decide)
  have last : (n+75).toNat = n.toNat+75 := TickMemberFrame.upper n (by omega) 75 (by decide)
  exact ⟨eq (n+10) (by omega) (by omega),
    ⟨(wide 27 (by decide)).trans h.dest.member.qty,(wide 43 (by decide)).trans h.dest.member.weight,
      (wide 59 (by decide)).trans h.dest.member.cash⟩,
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => eq j (by omega) (by omega))⟩

theorem target (h : Pair s a b m n) (post : TickDeparture.Post s t a.p a.loc a.raw c) :
    TickBody.Input t b.p n b.loc.offset (middle a b c) b.x := by
  have lo := h.dest.lo
  have hi := h.dest.sep
  have sp := post.level
  have room := h.stack
  obtain ⟨off,fields,cash⟩ := member h post
  refine ⟨?_,?_,by omega,by omega,hi,h.dest.off,off.trans h.dest.index,fields,?_,h.dest.limits⟩
  · unfold middle
    split
    · next eq => rw [← eq];exact post.data
    · next ne =>
      have apart := h.pages.separated ne
      have size := h.dest.size
      have lay := TickCounter.layout h.old.data h.old.size h.old.off
      unfold TickPath.apart at apart
      exact FundEvent.move h.dest.data (fun j ge lt =>
        post.keep j (by omega) (outsidePage lay (by unfold inSpanNat;omega)))
  · unfold middle
    split
    · exact (TickRevisit.sizes h.old.size h.old.off c).2.2
    · exact h.dest.size
  · rw [cash,h.dest.whole]

theorem positive (h : Pair s a b m n) {g : Nat} (ok : TickDeparture.accepts a.raw a.loc.offset a.x g c)
    (st : stay a b = true) : 0 < (entry (middle a b c) b.loc.offset).generation := by
  obtain ⟨eq,_,pos,_⟩ := stayed h.pages h.old.size h.old.off (of_decide_eq_true st) ok
  rw [eq]
  exact pos

end Program.TickHandoff
