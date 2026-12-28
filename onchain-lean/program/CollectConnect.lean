import CollectWalk

namespace Program.CollectConnect
open LeanSVM LeanSVM.Verify CollectWalk

/-! A preparation consists of one selected snapshot, the checked
settlement and one accumulation. Read the quantity before the slot
is examined. Validation does not mutate that quantity. -/
def scaled (ctx slot r a : Ptr) (s : SvmState) :=
  let q := s.readU64 (slot+4)
  accumulate ctx slot r a (CollectLeg.size q) (q ≥ 0x8000000000000000)

theorem tail (ctx slot r a : Ptr) (s : SvmState) :
    CollectWalk.after ctx slot r a s =
      (CollectRow.run slot a r >>= fun _ => scaled ctx slot r a s) s := by
  rw [CollectWalk.after,CollectRow.run,GovernRole.assoc]
  have read : loadU64 slot 4 s = .ok (s.readU64 (slot+4)) s := rfl
  rw [CollectBounds.step read,CollectBounds.step read,GovernRole.assoc]
  simp only [CollectLeg.size,CollectLeg.short,scaled,decide_eq_true_eq]

theorem unchanged {a : Ptr} {t w : SvmState} (h : CollectRates.check a t = .ok () w) :
    w = t := by
  simp only [CollectRates.check,bind_ok_iff,require_ok_iff,loadU16,rawLoadU16,loadU64,
    rawLoadU64,SvmStep.ok.injEq] at h
  grind

theorem snapshot (ctx slot : Ptr) (s t : SvmState) (a : Ptr) :
    Collect.snapshot ctx slot s = .ok a t ↔
      resolve ctx slot s = .ok a t ∧ CollectRates.check a t = .ok () t := by
  rw [CollectWalk.snapshot,bind_ok_iff]
  simp only [bind_ok_iff,OwnerContext.one,Pure.pure,SolanaM.pure,SvmStep.ok.injEq]
  constructor
  · rintro ⟨b,u,first,w,check,rfl,rfl⟩
    have same := unchanged check
    subst w
    exact ⟨first,check⟩
  · rintro ⟨first,check⟩
    exact ⟨_,_,first,_,check,rfl,rfl⟩

theorem success (ctx slot r : Ptr) (s z : SvmState) :
    Collect.prepare ctx slot r s = .ok () z ↔
    ∃ a t u, resolve ctx slot s = .ok a t ∧
      CollectSerialized.step slot a r t = .ok () u ∧ scaled ctx slot r a t u = .ok () z := by
  rw [CollectWalk.first,bind_ok_iff]
  simp only [snapshot,tail,bind_ok_iff,OwnerContext.one,CollectSerialized.step]
  constructor
  · rintro ⟨a,t,⟨first,check⟩,u,row,post⟩
    exact ⟨a,t,u,first,⟨_,check,row⟩,post⟩
  · rintro ⟨a,t,u,first,⟨w,check,row⟩,post⟩
    have same := unchanged check
    subst w
    exact ⟨a,t,⟨first,check⟩,u,row,post⟩

theorem prepared {s t : SvmState} {ctx p a r : Ptr} {m risk : Venue.CashWire.Raw} {i : Nat}
    (small : i < 16) (im : CollectSerialized.Images t p a r m risk)
    (resolved : resolve ctx (CollectSerialized.slot p i) s = .ok a t) (z : SvmState) :
    let slot := CollectSerialized.slot p i
    let x := CollectRates.row m risk i
    Collect.prepare ctx slot r s = .ok () z ↔ Venue.Portfolio.valid x = true ∧
      ∃ u, CollectSerialized.step slot a r t = .ok () u ∧
        CollectRow.Result t u r x ∧ scaled ctx slot r a t u = .ok () z := by
  intro slot x
  have spec := CollectSerialized.checked im small
  rw [success]
  constructor
  · rintro ⟨b,v,u,first,row,post⟩
    change resolve ctx (CollectSerialized.slot p i) s = .ok b v at first
    rw [resolved] at first
    cases first
    obtain ⟨valid,output⟩ := spec.committed row
    exact ⟨valid,u,row,output,post⟩
  · rintro ⟨_,u,row,_,post⟩
    exact ⟨_,_,_,resolved,row,post⟩

end Program.CollectConnect
