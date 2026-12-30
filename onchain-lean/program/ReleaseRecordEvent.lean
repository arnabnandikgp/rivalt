import ReleaseMember

namespace Program.ReleaseRecordEvent
open LeanSVM LeanSVM.Verify Venue Wire CashWire Governance OwnerImage TickRecord
open ReleaseChanged ReleaseRevision

/-! Connect the account revision to the event. The pre-revision
location is already the result of the migration. -/
def run (ctx r : Ptr) : SolanaM Unit := do
  Owner.bump r 108
  Release.changed ctx r

structure Input (s : SvmState) (ctx r : Ptr) (d l rec : Raw) (loc : Bytes) : Prop where
  image : BytesAt s r (update rec loc).data
  size : rec.data.length = 124
  length : loc.length = 27
  domain : key rec 42 = d.account.key
  market : field rec 75 4 = field l 42 4
  space : 256 ≤ s.stackSp.toNat
  old : s.stackSp.toNat ≤ (ctx+240).toNat
  dest : s.stackSp.toNat ≤ (ctx+328).toNat
  sep : (ctx+328).toNat+83 ≤ r.toNat
  order : (ctx+240).toNat+83 ≤ (ctx+328).toNat

structure Post (s t : SvmState) (r : Ptr) (raw : Raw) (event : Bytes) : Prop where
  data : BytesAt t r raw.data
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf (OwnerTriple.logged s [event])
  level : t.stackSp.toNat+256 = s.stackSp.toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → ¬ inSpanNat (r+108) 8 j → t.mem j = s.mem j

variable {s t : SvmState} {ctx r seq : Ptr} {d l rec : Raw} {loc : Bytes} {x y : Venue.Tick.Member}

theorem exhausted (h : Input s ctx r d l rec loc) (no : Transfer.next (word rec 108) = none) :
    run ctx r s = .err 6010 s := by
  rw [run,CollectSequence.refused (show Owner.bump r 108 s = .err 6010 s by
    rw [bump h.image h.size h.length,no])]

theorem changed (h : Input s ctx r d l rec loc) (seq : Ptr) :
    ReleaseChanged.Input (s.writeU64 (r+108) seq) ctx r (ReleaseRevision.record rec loc seq) ∧
    ∀ j : Ptr, ¬ inSpanNat (r+108) 8 j → (s.writeU64 (r+108) seq).mem j = s.mem j := by
  obtain ⟨out,len⟩ := written h.image h.size h.length seq
  have fit := out.data.fits
  have pos : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k := 108) (by omega)
  have lo := h.dest
  have hi := h.sep
  refine ⟨⟨⟨out.data,by change s.stackSp.toNat ≤ r.toNat;omega⟩,len,h.space,h.old,h.dest⟩,?_⟩
  intro j no
  unfold inSpanNat at no
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

theorem emitted (h : Input s ctx r d l rec loc) (yes : Transfer.next (word rec 108) = some seq)
    (old : present s (ctx+240) = decide ((field rec 81 27).head? = some 1))
    (dest : present s (ctx+328) = decide (loc.head? = some 1))
    (eq : present s (ctx+240) = present s (ctx+328))
    (live : present s (ctx+240) = true → ReleaseMember.Image s (ctx+240) (field rec 81 27) x ∧
      ReleaseMember.Image s (ctx+328) loc y) :
    ∃ t, run ctx r s = .ok () t ∧ Post s t r (ReleaseRevision.record rec loc seq)
      (Venue.Release.changeLog d l rec seq x y loc) := by
  let v := s.writeU64 (r+108) seq
  obtain ⟨ih,keep⟩ := changed h seq
  have record := ih.data.image
  have size := ih.size
  have top := record.fits
  have pos : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k := 108) (by omega)
  have sep := h.sep
  have order := h.order
  have first : present v (ctx+240) = present s (ctx+240) :=
    congrArg (fun b : UInt8 => b == 1) (keep (ctx+240) (by unfold inSpanNat;omega))
  have last : present v (ctx+328) = present s (ctx+328) :=
    congrArg (fun b : UInt8 => b == 1) (keep (ctx+328) (by unfold inSpanNat;omega))
  have members (isLive : present v (ctx+240) = true) :
      FundBuffer.Source v (ctx+240) (ReleaseMember.payload (field rec 81 27) x) ∧
      FundBuffer.Source v (ctx+328) (ReleaseMember.payload loc y) ∧
      (ReleaseMember.payload (field rec 81 27) x).length = 75 ∧ (ReleaseMember.payload loc y).length = 75 := by
    obtain ⟨a,b⟩ := live (first.symm.trans isLive)
    obtain ⟨_,_,one,l1⟩ := ReleaseMember.log (ReleaseMember.move a ih.old
      (fun j ge lt => keep j (by unfold inSpanNat;omega)))
    obtain ⟨_,_,two,l2⟩ := ReleaseMember.log (ReleaseMember.move b ih.dest
      (fun j ge lt => keep j (by unfold inSpanNat;omega)))
    exact ⟨one,two,l1,l2⟩
  obtain ⟨u,op,done⟩ := ReleaseChanged.run ih (first.trans (eq.trans last.symm)) members
  rw [ReleaseRevision.payload h.size h.length h.domain h.market,first] at done
  have post : Result v u (Venue.Release.changeLog d l rec seq x y loc) := by
    cases flag : present s (ctx+240)
    · have a : (field rec 81 27).head? ≠ some 1 := of_decide_eq_false (old.symm.trans flag)
      have b : loc.head? ≠ some 1 := of_decide_eq_false (dest.symm.trans (eq.symm.trans flag))
      rw [Venue.Release.noPageEvent d l rec seq x y loc a b]
      rw [flag] at done
      simpa only [header,List.append_assoc,Bool.false_eq_true,ite_false] using done
    · obtain ⟨a,b⟩ := live flag
      rw [Venue.Release.changeLog,(ReleaseMember.log a).1,(ReleaseMember.log b).1]
      rw [flag] at done
      exact done
  have inc : Owner.bump r 108 s = .ok () v := by rw [bump h.image h.size h.length,yes]
  have lo := ih.data.above
  exact ⟨u,(bind_ok_iff ..).mpr ⟨(),v,inc,op⟩,FundEvent.move record
    (fun j ge _ => post.event.keep j (Nat.le_trans lo ge)),post.event.trace,post.level,
    fun j ge no => (post.event.keep j ge).trans (keep j no)⟩

end Program.ReleaseRecordEvent
