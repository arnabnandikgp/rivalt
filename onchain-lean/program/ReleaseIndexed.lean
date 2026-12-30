import ReleaseLive

namespace Program.ReleaseIndexed
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage TickPath TickRule
open ReleaseLive

/-! The selected pages and the revised record are still present at
the first event. The remaining movement and counters follow later. -/
def run (ctx layout r : Ptr) : SolanaM Unit := do
  Tick.migrate ctx layout r
  ReleaseRecordEvent.run ctx r

structure Post (s t : SvmState) (ctx r : Ptr) (d l rec : Raw) (xs : List Raw) (a b : Site)
    (seq cap : Ptr) (out : Venue.Tick.Change) (c z : Venue.Tick.Cell) : Prop where
  left : RiskWire.lookup out.pages a.raw.account.key = some (source a b c z)
  right : RiskWire.lookup out.pages b.raw.account.key = some (final a b c z)
  other : ∀ k, k ≠ a.raw.account.key → k ≠ b.raw.account.key →
    RiskWire.lookup out.pages k = RiskWire.lookup xs k
  origin : BytesAt t a.p (source a b c z).data
  destination : BytesAt t b.p (final a b c z).data
  record : BytesAt t r (ReleaseRevision.record rec out.location seq).data
  balance : TickAccounting.Balance a b c z (generation rec) cap
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf
    (OwnerTriple.logged s [Venue.Release.changeLog d l rec seq a.x b.x out.location])
  level : t.stackSp.toNat+704 = s.stackSp.toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → TickPatch.outside a.p a.loc.offset j →
    TickPatch.outside b.p b.loc.offset j → ¬ inSpanNat (ctx+328+19) 8 j →
    ¬ inSpanNat r 124 j → t.mem j = s.mem j

variable {s t u : SvmState} {ctx layout r cap seq : Ptr} {e : Env} {d l rec : Raw}
    {xs : List Raw} {a b : Site}

theorem decision (h : Input s ctx layout r cap e d l rec xs a b) :
    (∃ u, run ctx layout r s = .ok () u) ↔
      (∃ out, Venue.Tick.migrate e l rec xs a.x b.x false = some out) ∧
      ∃ seq, Transfer.next (word rec 108) = some seq := by
  rw [← TickReceipt.decision h.migrate]
  constructor
  · rintro ⟨u,op⟩
    obtain ⟨⟨⟩,t,mig,last⟩ := (bind_ok_iff ..).mp op
    refine ⟨⟨t,mig⟩,?_⟩
    cases eq : Transfer.next (word rec 108) with
    | some n => exact ⟨n,rfl⟩
    | none =>
      obtain ⟨_,_,_,post⟩ := TickMigrate.receipt h.migrate.program h.migrate.live mig
      rw [ReleaseRecordEvent.exhausted (images h post).1 eq] at last
      contradiction
  · rintro ⟨⟨t,mig⟩,seq,yes⟩
    obtain ⟨_,_,_,post⟩ := TickMigrate.receipt h.migrate.program h.migrate.live mig
    obtain ⟨u,op,_⟩ := emit h post yes
    exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,mig,op⟩⟩

theorem receipt (h : Input s ctx layout r cap e d l rec xs a b)
    (op : run ctx layout r s = .ok () u) :
    ∃ out seq c z, Venue.Tick.migrate e l rec xs a.x b.x false = some out ∧
      Transfer.next (word rec 108) = some seq ∧ Post s u ctx r d l rec xs a b seq cap out c z := by
  obtain ⟨seq,yes⟩ := ((decision h).mp ⟨u,op⟩).2
  obtain ⟨⟨⟩,t,mig,last⟩ := (bind_ok_iff ..).mp op
  obtain ⟨out,c,z,host,left,right,other,_,post,ok,bal⟩ := TickReceipt.indexed h.migrate mig
  obtain ⟨v,runEvent,event⟩ := emit h post yes
  have eq := (SvmStep.ok.inj (last.symm.trans runEvent)).2
  subst v
  have loc : out.location = Venue.Tick.location b.loc z.generation := by
    have expected := (TickAgreement.host (out := change a b xs c z) h.migrate.context
      h.migrate.program.pair.pages).mpr ⟨c,z,ok,rfl⟩
    rw [Option.some.inj (host.symm.trans expected)]
    unfold change
    split <;> rfl
  have low := h.migrate.program.pair.old.lo
  have aa := h.migrate.live.beforeA
  have bb := h.migrate.live.beforeB
  have order := h.order
  have sep := h.migrate.live.recData.sep
  have top := h.migrate.live.recData.image.fits
  have sz := h.migrate.live.recData.size
  have x := post.level
  have y := event.level
  have addr : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k := 108) (by omega)
  have keep (j : Ptr) (ge : r.toNat+124 ≤ j.toNat) : u.mem j = t.mem j :=
    event.keep j (by omega) (by unfold inSpanNat;omega)
  refine ⟨out,seq,c,z,host,yes,left,right,other,
    FundEvent.move post.left (fun j ge _ => keep j (by omega)),
    FundEvent.move post.right (fun j ge _ => keep j (by omega)),by rw [loc];exact event.data,bal,
    ?_,by omega,?_⟩
  · rw [loc,event.trace]
    exact OwnerEmit.loggedTrace _ post.trace
  · intro j ge A B M R
    exact (event.keep j (by omega) (by unfold inSpanNat at *;omega)).trans (post.keep j ge A B M R)

end Program.ReleaseIndexed
