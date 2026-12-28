import ActivateWindow

namespace Program.ActivateOrdinary
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveTime ActivateWindow ObserveMarkRoute

structure Context (s : SvmState) (p : Ptr) (a : Raw) (c : RiskWire.Clock) : Prop where
  snap : BytesAt s p a.data
  size : a.data.length = 243
  above : s.stackSp.toNat ≤ p.toNat
  room : 40 ≤ s.stackSp.toNat
  clock : Place (ptr s)
  slot : s.slot.toNat = c.slot
  time : s.unixTimestamp.toBitVec.toInt = c.time

def step (p rev : Ptr) : SolanaM Unit := do
  profile p rev
  let clock ← stackAlloc 40
  Owner.check ((← getClock clock) == 0)
  ActivateWindow.check p clock
  ActivateBounds.check p

theorem parts (p rev : Ptr) : Activate.ordinary p rev = step p rev := by
  simp only [step,profile,ActivateWindow.check,ActivateBounds.check,GovernRole.assoc]
  rfl

abbrev result (s : SvmState) := stamp (start s) (ptr s)

variable {s : SvmState} {p : Ptr} {a : Raw} {c : RiskWire.Clock}

theorem clock (h : Context s p a c) :
    getClock (ptr s) (start s) = .ok 0 (result s) ∧
    Values (result s) (ptr s) c ∧ GovernInput.Frame s (result s) 40 := by
  have top : (ptr s).toNat+40 = s.stackSp.toNat := by
    rw [ptr,u64_sub_toNat_noWrap (by exact h.room),show (40:Ptr).toNat = 40 by rfl]
    have := h.room
    omega
  obtain ⟨op,read⟩ := ObserveTime.read (s := start s) (c := c) h.clock h.slot h.time
  exact ⟨op,read.data,top,fun x hx => read.keep x (by omega),read.quiet⟩

theorem checked (h : Context s p a c) (rev : UInt64) (t : SvmState) :
    Activate.ordinary p rev s = .ok () t ↔ Activation.ordinary c a rev ∧ t = result s := by
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  obtain ⟨call,vals,frame⟩ := clock h
  have im := OwnerScratch.keepInput h.snap h.above (GovernInput.below frame)
  have test := current im h.size vals
  have bounds := ActivateBounds.checked im h.size
  have pre := ready h.snap h.size rev
  rw [parts,step,bind_ok_iff,OwnerContext.one,ordinary]
  have ok : Owner.check true (result s) = .ok () (result s) := rfl
  constructor
  · rintro ⟨u,guard,last⟩
    obtain ⟨first,equal⟩ := (pre _).mp guard
    subst u
    simp only [Bind.bind,SolanaM.bind,alloc,call,beq_self_eq_true,ok] at last
    cases op : ActivateWindow.check p (ptr s) (result s) with
    | err => rw [op] at last;contradiction
    | ok v w =>
      cases v
      obtain ⟨active,rfl⟩ := (test _).mp op
      rw [op] at last
      have b := (bounds t).mp last
      exact ⟨⟨first,active,b.1⟩,b.2⟩
  · rintro ⟨⟨first,active,b⟩,rfl⟩
    refine ⟨s,(pre _).mpr ⟨first,rfl⟩,?_⟩
    have live := (test _).mpr ⟨active,rfl⟩
    simp only [Bind.bind,SolanaM.bind,alloc,call,beq_self_eq_true,ok,live]
    exact (bounds _).mpr ⟨b,rfl⟩

end Program.ActivateOrdinary
