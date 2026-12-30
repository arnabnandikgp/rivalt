import ObserveTime

namespace Program.ObservePublish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents ObserveTime

structure Effect (s post : SvmState) (ap clock : Ptr) (c : RiskWire.Clock) (r : Raw) (ev : Bytes) : Prop where
  snap : BytesAt post ap r.data
  size : r.data.length = 243
  time : Values post clock c
  frame : ∀ x : Ptr, clock.toNat+40 ≤ x.toNat → ¬ inSpanNat ap 243 x → post.mem x = s.mem x
  trace : traceOf post = traceOf (OwnerTriple.logged s [ev])

def publish (mp sp ap feed clock : Ptr) : SolanaM Unit := do
  Owner.bump ap 230
  ObserveProject.save mp sp ap feed
  Observe.emitRisk ap clock

variable {s t u : SvmState} {mp sp ap feed clock : Ptr} {a m st f : Raw} {c : RiskWire.Clock}

theorem effect {r : Raw} {ev : Bytes}
    (h : ObserveWrite.Block 243 s t ap r.data) (level : t.stackSp = s.stackSp)
    (sent : GovernEmit.Emits t u ev) (now : Values s clock c)
    (above : s.stackSp.toNat ≤ clock.toNat) (bound : clock.toNat+40 ≤ ap.toNat) :
    Effect s u ap clock c r ev := by
  have size := h.full
  have lim := ap.toNat_lt
  refine ⟨OwnerScratch.keepInput h.out.data (by rw [level];omega)
    (show OwnerScratch.Below t u u.stackSp from ⟨rfl,sent.keep⟩),size,?_,?_,
    sent.trace.trans (OwnerEmit.loggedTrace _ h.out.quiet)⟩
  · apply now.preserved (by omega)
    intro x lo hi
    rw [sent.keep _ (by rw [level];omega),h.out.frame _ (by unfold inSpanNat;omega)]
  · intro x lo out
    rw [sent.keep _ (by rw [level];omega),h.out.frame _ (by rw [size];exact out)]

theorem written (h : ObserveApprove.Inputs s mp sp ap feed clock m st a f c)
    (key : BytesAt s (AccountView.keyPtr feed) (asBytes f.account.key))
    (layout : ObserveWrite.Layout mp sp ap feed) (id : field a 75 4 = field m 42 4)
    (above : s.stackSp.toNat ≤ clock.toNat) (bound : clock.toNat+40 ≤ ap.toNat)
    (room : 184 ≤ s.stackSp.toNat) {seq : UInt64} (next : Transfer.next (word a 230) = some seq) :
    ∃ post, publish mp sp ap feed clock s = .ok () post ∧
      Effect s post ap clock c (Observation.projected a m st f seq) (Observation.event c.slot a m st f seq) := by
  have old : s.readU64 (ap+230) = word a 230 := OwnerRead.wordAt h.snap 230 (by rw [h.sz];decide)
  have inc := OwnerProof.bumpStep s ap 230
  rw [old,next] at inc
  obtain ⟨t,step,out,level⟩ := ObserveWrite.saveImage h key layout seq
  have fit := ap.toNat_lt
  have slot : (t.readU64 clock).toNat = c.slot := by
    have eq : t.readU64 clock = s.readU64 clock := by
      apply MemBytes.readU64_of_mem_eq (by omega)
      intro x lo hi
      apply out.out.frame
      unfold inSpanNat;omega
    rw [eq,h.slot]
  obtain ⟨u,op,sent⟩ := ObserveEmit.emit out.out.data out.full (by rw [level];omega)
    (by rw [level];omega) (by rw [level];omega) (by omega) slot
  rw [ObserveEmit.event (ObserveFields.fields h.ms h.ss h.fs h.sz seq id)] at sent
  refine ⟨u,?_,effect out level sent ⟨h.slot,h.now⟩ above bound⟩
  simp only [publish,Bind.bind,SolanaM.bind,inc,step,op]

theorem advanced (im : BytesAt s ap a.data) (sz : a.data.length = 243)
    (ok : publish mp sp ap feed clock s = .ok () t) : ∃ seq, Transfer.next (word a 230) = some seq := by
  have old : s.readU64 (ap+230) = word a 230 := OwnerRead.wordAt im 230 (by omega)
  cases next : Transfer.next (word a 230) with
  | none => simp only [publish,Bind.bind,SolanaM.bind,OwnerProof.bumpStep,old,next] at ok;contradiction
  | some seq => exact ⟨seq,rfl⟩

end Program.ObservePublish
