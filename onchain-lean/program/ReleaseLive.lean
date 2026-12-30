import ReleaseRecordEvent

namespace Program.ReleaseLive
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage WideMemory TickPath TickRule
open TickLocationImage TickHandoff

/-! Carry the old member across migration. The new member keeps only
its three wide values. Read the full stamped location from the actual
output of migration. -/
structure Input (s : SvmState) (ctx layout r cap : Ptr) (e : Env) (d l rec : Raw)
    (xs : List Raw) (a b : Site) : Prop where
  migrate : TickReceipt.Input s ctx layout r cap e l rec xs a b
  stack : 704 ≤ s.stackSp.toNat
  order : (ctx+240).toNat+83 ≤ (ctx+328).toNat
  old : BytesAt s (ctx+240) (locationBytes a.loc)
  domain : key rec 42 = d.account.key

variable {s t : SvmState} {ctx layout r cap : Ptr} {e : Env} {d l rec : Raw}
    {xs : List Raw} {a b : Site} {c z : Venue.Tick.Cell}

theorem images (h : Input s ctx layout r cap e d l rec xs a b)
    (post : TickMigrate.Post s t ctx r rec a b c z) :
    ReleaseRecordEvent.Input t ctx r d l rec (Venue.Tick.location b.loc z.generation) ∧
    ReleaseMember.Image t (ctx+240) (field rec 81 27) a.x ∧
    ReleaseMember.Image t (ctx+328) (Venue.Tick.location b.loc z.generation) b.x := by
  have pair := h.migrate.program.pair
  have record := h.migrate.live.recData
  have size := record.size
  have top := record.image.fits
  have beforeA := h.migrate.live.beforeA
  have beforeB := h.migrate.live.beforeB
  have lo := pair.old.lo
  have hi := record.sep
  have order := h.order
  have stack := h.stack
  have level := post.level
  have pos : (ctx+328+19).toNat = (ctx+328).toNat+19 :=
    TickMemberFrame.upper (ctx+328) (by omega) 19 (by decide)
  have la := TickCounter.layout pair.old.data pair.old.size pair.old.off
  have lb := TickCounter.layout pair.dest.data pair.dest.size pair.dest.off
  have keep (j : Ptr) (ge : (ctx+240).toNat ≤ j.toNat) (lt : j.toNat < r.toNat)
      (no : ¬ inSpanNat (ctx+328+19) 8 j) : t.mem j = s.mem j :=
    post.keep j (by omega) (outsidePage la (by unfold inSpanNat;omega))
      (outsidePage lb (by unfold inSpanNat;omega)) no (by unfold inSpanNat;omega)
  have old : ReleaseMember.Image s (ctx+240) (field rec 81 27) a.x := by
    rw [h.migrate.context.record.location]
    exact ⟨ReleaseMember.location h.old h.migrate.generation (by omega),
      TickRecord.widthLocation ..,rfl,pair.old.member,lo,by omega⟩
  have fieldEq (k : Nat) (bound : 27 ≤ k ∧ k ≤ 59) :
      value t (ctx+328+UInt64.ofNat k) = value s (ctx+328+UInt64.ofNat k) := by
    have atK := TickMemberFrame.upper (ctx+328) (by omega) k (by omega)
    exact unchanged (by unfold WideMemory.Fits;omega)
      (fun j ge lt => keep j (by omega) (by omega) (by unfold inSpanNat;omega))
  refine ⟨⟨post.record,size,TickRecord.widthLocation ..,h.domain,h.migrate.context.record.link.id,
    by omega,by omega,by omega,hi,order⟩,ReleaseMember.move old (by omega) ?_,
    ⟨post.member,TickRecord.widthLocation ..,rfl,?_,by omega,by omega⟩⟩
  · intro j ge lt
    exact keep j ge (by omega) (by unfold inSpanNat;omega)
  · exact ⟨(fieldEq 27 (by decide)).trans pair.dest.member.qty,
      (fieldEq 43 (by decide)).trans pair.dest.member.weight,
      (fieldEq 59 (by decide)).trans pair.dest.member.cash⟩

theorem emit (h : Input s ctx layout r cap e d l rec xs a b)
    (post : TickMigrate.Post s t ctx r rec a b c z) {seq : Ptr}
    (yes : Transfer.next (word rec 108) = some seq) :
    let loc := Venue.Tick.location b.loc z.generation
    ∃ u, ReleaseRecordEvent.run ctx r t = .ok () u ∧
      ReleaseRecordEvent.Post t u r (ReleaseRevision.record rec loc seq)
        (Venue.Release.changeLog d l rec seq a.x b.x loc) := by
  obtain ⟨data,old,dest⟩ := images h post
  have first := (ReleaseMember.log old).2.1
  have last := (ReleaseMember.log dest).2.1
  exact ReleaseRecordEvent.emitted data yes (by rw [first,old.active];rfl)
    (by rw [last,dest.active];rfl) (first.trans last.symm) (fun _ => ⟨old,dest⟩)

end Program.ReleaseLive
