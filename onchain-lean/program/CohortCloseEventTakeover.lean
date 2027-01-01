import CohortCloseEventChanges

namespace Program.CohortCloseEventTakeover
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage
open OwnerEvents hiding fields
open EventBuffer (descriptor)
open ReceiptFinalWords (Pair)
open CollectSequence (bind)
variable {s t : SvmState} {r pool p : Ptr} {a b : OrderRule.Row}
open CohortCloseEventInput

open CohortCloseEventHistory (start fields bump first copied)
open CohortCloseEventChanges (save changes totals)
open CollectLogLevel (Stable)

theorem parts (r pool : Ptr) :
    CohortCloseEmit.takeover r pool = (do
      let p ← FundBuffer.header 392 373 0x4ab0497a47c05fd6
      start r p
      fields r pool p
      changes r p
      sysLogData p 1 : SolanaM Unit) := by
  simp only [CohortCloseEmit.takeover,start,fields,bump,changes,save,FundBuffer.header,Owner.seed,
    UInt64.zero_add,GovernRole.assoc,CreateInvoke.pureBind]

theorem copiedStart (r p : Ptr) : Stable (start r p) := by
  unfold start
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  exact (CollectLogLevel.copy _ _ _)

theorem copiedFields (r pool p : Ptr) : Stable (fields r pool p) := by
  simp only [fields,bump,GovernRole.assoc]
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  exact (CollectLogLevel.copy _ _ _)

theorem savePair (cash : Pair) (p i : Ptr) : Stable (cash.store p i) := by
  unfold Pair.store
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _ s x t h
  cases h
  rfl

theorem stableSave (p : Ptr) (cash funds : Pair) : Stable (save p cash funds) := by
  unfold save
  refine CollectLogLevel.bind (savePair _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (savePair _ _ _) ?_
  intro _
  exact savePair _ _ _

theorem copiedChanges (r p : Ptr) : Stable (changes r p) := by
  unfold changes
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  exact stableSave _ _ _

theorem width {k i : Nat} {xs : Bytes} {len : Ptr}
    (endAt : FundBuffer.Prefix k s t p (descriptor p len ++ xs) i) :
    xs.length = i := by
  have eq := endAt.length
  simp only [descriptor,List.length_append,Wire.width] at eq
  omega

theorem logged (src : Takeover s r pool a b) (depth : 392 ≤ s.stackSp.toNat) :
    ∃ t, CohortCloseEmit.takeover r pool s = .ok () t ∧
      GovernEmit.Emits s t (takeover a b) ∧ t.stackSp = s.stackSp-392 := by
  obtain ⟨_,alloc,h⟩ := FundBuffer.startHeader s 392 373 0x4ab0497a47c05fd6
    (by decide) (by decide) depth
  obtain ⟨_,o1,c⟩ := first src h
  obtain ⟨_,o2,d⟩ := copied src c
  obtain ⟨_,o3,z⟩ := totals src d
  have size : (takeover a b).length = 373 := width z
  have done := EventBuffer.finishAt 373 (by decide) z.frame size
  have a1 := copiedStart r (s.stackSp-392)
  have a2 := copiedFields r pool (s.stackSp-392)
  have a3 := copiedChanges r (s.stackSp-392)
  refine ⟨_,?_,⟨OwnerEmit.loggedTrace _ z.frame.trace,z.frame.keeps⟩,?_⟩
  · rw [parts,bind alloc,bind o1,bind o2,bind o3]
    exact done
  · exact (a3 _ _ _ o3).trans ((a2 _ _ _ o2).trans ((a1 _ _ _ o1).trans
      (SweepFeesBuffer.headerDepth alloc)))

end Program.CohortCloseEventTakeover
