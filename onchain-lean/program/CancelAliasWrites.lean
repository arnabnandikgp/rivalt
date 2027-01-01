import CancelKeeperAdd

namespace Program.CancelAliasWrites
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open PlacementArea (Frame Space)
variable {s t u v w : SvmState} {p slot a n price rate : Ptr} {short seen : Bool}

/-- For repeated accounts we only need the write set. Even arbitrary
values of the price and position cannot affect the witness mask. -/
theorem marked (s : SvmState) (h : Space p) (a n price : Ptr) (short : Bool) :
    ∃ t, PlacementTotals.marked (p+64) a n price short s = .ok () t ∧ Frame s t p := by
  obtain ⟨u,a1,f⟩ := WideOperation.product s (h.fit 4) price 1000000
  obtain ⟨v,a2,g⟩ := WideOperation.sub u (h.fit 4) (p+64) a
  obtain ⟨w,a3,j⟩ := WideOperation.times v (h.fit 4) (p+64) n
  have fr := ((h.step 4 f).thenDo (h.step 4 g)).thenDo (h.step 4 j)
  erw [PlacementTotals.marked,bind a1,bind a2,bind a3]
  cases short with
  | false => exact ⟨w,rfl,fr⟩
  | true =>
    obtain ⟨z,a4,k⟩ := WideOperation.negate w (h.fit 4) (p+64)
    exact ⟨z,a4,fr.thenDo (h.step 4 k)⟩

theorem claim (s : SvmState) (h : Space p) (slot a n price : Ptr) (short : Bool) :
    ∃ t, PlacementTotals.claim (p+64) slot a n price short s = .ok () t ∧ Frame s t p := by
  obtain ⟨u,a1,f⟩ := marked s h (a+181) n price short
  obtain ⟨v,a2,g⟩ := WideOperation.sub u (h.fit 4) (p+64) (slot+12)
  obtain ⟨w,a3,j⟩ := WideOperation.add v (h.fit 4) (p+64) (slot+44)
  obtain ⟨y,a4,k⟩ := WideOperation.add w (h.fit 4) (p+64) (slot+60)
  obtain ⟨z,a5,l⟩ := WideOperation.add y (h.fit 4) (p+64) (slot+28)
  refine ⟨z,?_,(((f.thenDo (h.step 4 g)).thenDo (h.step 4 j)).thenDo (h.step 4 k)).thenDo
    (h.step 4 l)⟩
  erw [PlacementTotals.claim,bind a1,bind a2,bind a3,bind a4]
  exact a5

theorem append (s : SvmState) (h : Space p) (slot a n price rate : Ptr) (short : Bool) :
    ∃ t, CancelKeeperTotals.append p slot a n price rate short s = .ok () t ∧ Frame s t p := by
  obtain ⟨u,a1,f⟩ := WideOperation.product s (h.fit 5) n price
  obtain ⟨v,a2,g⟩ := WideOperation.times u (h.fit 5) (p+80) rate
  have op : PlacementTotals.weighted (p+80) n price rate s = .ok () v := by
    erw [PlacementTotals.weighted,bind a1]
    exact a2
  obtain ⟨w,a3,j⟩ := WideOperation.add v (h.fit 0) p (p+80)
  obtain ⟨y,a4,k⟩ := claim w h slot a n price short
  obtain ⟨z,a5,l⟩ := WideOperation.add y (h.fit 3) (p+48) (p+64)
  refine ⟨z,?_,((((h.step 5 f).thenDo (h.step 5 g)).thenDo (h.step 0 j)).thenDo k).thenDo
    (h.step 3 l)⟩
  erw [CancelKeeperTotals.append,bind op,bind a3,bind a4]
  exact a5

theorem add (h : Space p) (pos : CollectMagnitudes.Space s slot) {found : Bool}
    (op : CancelKeeperRow.add p slot a seen s = .ok found t) :
    ∃ k u, k ≤ 48 ∧ GovernInput.Frame s u k ∧ Frame u t p := by
  let q := s.readU64 (slot+4)
  have size : (PlacementPortfolio.size q).toNat = (CollectLeg.leg s slot).q.natAbs :=
    by
      have calcSize := (CollectLeg.quantity q).1
      simp only [CollectLeg.size,CollectLeg.short,decide_eq_true_eq] at calcSize
      exact calcSize
  have sign : decide (q ≥ 0x8000000000000000) = true ↔ (CollectLeg.leg s slot).q < 0 :=
    (CollectLeg.quantity q).2
  obtain ⟨u,k,cap,fr,test⟩ := CancelKeeperChecked.exactCode pos size sign
  rw [CancelKeeperRow.add,bind (RouteRule.wordLoad ..)] at op
  split at test
  · rw [bind test,bind (RouteRule.wordLoad ..),bind_ok_iff] at op
    obtain ⟨r,v,read,step⟩ := op
    rw [loadU16_ok_iff] at read
    have same := read.2
    subst v
    obtain ⟨z,update,out⟩ := append u h slot a (PlacementPortfolio.size q) (u.readU64 (a+135))
      r.toUInt64 (decide (q ≥ 0x8000000000000000))
    rw [bind update,pure_ok_iff] at step
    exact ⟨k,u,cap,fr,step.2 ▸ out⟩
  · rw [refused test] at op
    contradiction

end Program.CancelAliasWrites
