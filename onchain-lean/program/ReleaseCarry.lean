import ReleaseBranch

namespace Program.ReleaseCarry
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage OwnerEvents ReleaseRoute
open ReleaseBranch ReleaseContinuity

/-! The last cash writes observe the same ledger and initial slot.
They do not touch the record or either selected page. -/
structure Input (s : SvmState) (b : Slots) (ctx : Ptr) (z : Plan) (mode : Mode)
    (o m p l : Raw) (amount : Nat) : Prop where
  branch : mode.Input s b ctx z
  money : ReleaseMoney.Input s b.margin b.pos ctx (AccountView.dataPtr b.ledger)
    (UInt64.ofNat z.e.clock.slot) o m p l amount
  layout : Layout s b ctx
  room : 240+mode.cost < s.stackSp.toNat

variable {s t u : SvmState} {b : Slots} {ctx seq rev n left right : Ptr} {z : Plan} {mode : Mode}
    {o m p l ledger : Raw} {amount : Nat} {out : Venue.Tick.Change}
    (h : Input s b ctx z mode o m p l amount)
    (post : Post s t b ctx z mode seq out)

include h in
theorem below (j : Ptr) (lt : j.toNat < (AccountView.dataPtr b.ledger).toNat+76) :
    mode.outside j := by
  cases mode with
  | inactive => trivial
  | indexed a dest cap =>
    obtain ⟨_,_,_,x,y,live⟩ := h.branch
    have old := live.migrate.program.pair.old
    have new := live.migrate.program.pair.dest
    exact ⟨TickHandoff.outsidePage (TickCounter.layout old.data old.size old.off)
      (by unfold inSpanNat;omega),TickHandoff.outsidePage (TickCounter.layout new.data new.size new.off)
      (by unfold inSpanNat;omega)⟩

include h post in
theorem money :
    ReleaseMoney.Input t b.margin b.pos ctx (AccountView.dataPtr b.ledger)
      (UInt64.ofNat z.e.clock.slot) o m p l amount := by
  have endAt := h.money.ledger.image.fits
  rw [(ReleaseLedger.data h.money.ledger.size amount).1] at endAt
  have le := h.money.keys.firstEnd
  have hi := h.money.cash.sep
  have slotEq : t.slot = s.slot := congrArg (fun q => q.2.1) post.trace
  have preserved := protect h.layout endAt post.level slotEq
    (fun j ge lt => post.keep j ge (below h j lt)) (by omega)
  exact advance h.money h.layout preserved h.room (by cases mode <;> simp [Mode.cost])

variable (last : ReleaseFinish.Post t u b.margin b.pos (AccountView.dataPtr b.ledger)
  (UInt64.ofNat z.e.clock.slot) n left right rev o m p ledger)

include h post last in
theorem outputs (mig : z.migration = some out) :
    BytesAt u (AccountView.dataPtr b.record) (ReleaseRevision.record z.record out.location seq).data ∧
    mode.pages u z out := by
  have lo := h.money.keys.first.above
  have top := h.money.keys.firstEnd
  have first := h.money.cash.sep
  have second := h.layout.position
  have third := h.layout.record
  have lev := post.level
  have keep (j : Ptr) (ge : (AccountView.dataPtr b.record).toNat ≤ j.toNat)
      (apart : ¬ inSpanNat (AccountView.dataPtr b.ledger) 76 j) : u.mem j = t.mem j :=
    last.frame j (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega) apart
  have len : (ReleaseRevision.record z.record out.location seq).data.length = 124 := by
    have props : z.record.data.length = 124 ∧ out.location.length = 27 := by
      cases mode with
      | inactive =>
        have ih : ReleaseInactive.Input s ctx (AccountView.dataPtr b.record)
            z.domain z.layout z.record z.x z.y z.orders := h.branch
        have eq := TickRule.inactive ih.link ih.pending ih.flat z.e z.xs
        rw [Option.some.inj (mig.symm.trans eq)]
        exact ⟨ih.data.size,ReleaseInactive.length _⟩
      | indexed a dest cap =>
        obtain ⟨ord,x,y,_,_,ih⟩ := h.branch
        rw [Plan.migration,ord,x,y] at mig
        obtain ⟨c,d,_,eq⟩ := (TickAgreement.host ih.migrate.context ih.migrate.program.pair.pages).mp mig
        refine ⟨ih.migrate.live.recData.size,?_⟩
        rw [← eq,TickRule.change]
        split <;> exact TickRecord.widthLocation ..
    have sz : (put z.record.data 81 out.location).length = 124 := TickRecord.size props.1 props.2
    exact (length64 _ 108 seq (by rw [sz];decide)).trans sz
  refine ⟨FundEvent.move post.record (fun j ge lt => keep j ge (by unfold inSpanNat;omega)),?_⟩
  cases mode with
  | inactive => exact post.pages
  | indexed a dest cap =>
    obtain ⟨_,_,_,x,y,_⟩ := h.branch
    obtain ⟨c,d,one,two,other,A,B,balance⟩ := post.pages
    exact ⟨c,d,one,two,other,FundEvent.move A (fun j ge _ =>
      keep j (by omega) (by unfold inSpanNat;omega)),FundEvent.move B (fun j ge _ =>
      keep j (by omega) (by unfold inSpanNat;omega)),balance⟩

end Program.ReleaseCarry
