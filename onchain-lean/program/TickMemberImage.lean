import TickMemberRoute

namespace Program.TickMemberImage
open LeanSVM LeanSVM.Verify Venue OwnerImage TickMemberFrame TickMemberFunds TickMemberWeight
open TickMemberClear TickMemberLive TickMemberRoute

/-! The program first checks fractional backing. Orders have priority
over the flat test. Only an active, order-free leg requires a tick. -/
structure Inputs (s : SvmState) (dst p r width fraction : Ptr) (l : Rivalt.Risk.Leg)
    (orders : Bool) : Prop where
  space : Room s dst
  above : dst.toNat+83 ≤ p.toNat
  endPos : p.toNat+157 ≤ 2^64
  fractionWord : s.readU64 (p+149) = fraction
  quantity : TickIndex.lots (s.readU64 (p+57)) = l.q
  pending : (s.readU32 (p+145) != 0) = orders
  active : orders = false → l.q ≠ 0 → Separate s p r ∧ Words s dst p r l ∧ Live l width

def LocationOK (l : Rivalt.Risk.Leg) (cash fraction width : Ptr) (orders : Bool) :=
  orders = true ∨ l.q = 0 ∨ TickLocate.valid (Venue.Tick.atTick (member l cash fraction) width.toNat)

def Image (s t : SvmState) (dst cash fraction width : Ptr) (l : Rivalt.Risk.Leg)
    (orders : Bool) : Prop :=
  t.readU64 (dst+75) = cash ∧
  if orders then Frame s t dst 0 ∧ BytesAt t dst (2 :: Creation.zeros 26)
  else if l.q = 0 then Frame s t dst 0 ∧ BytesAt t dst (Creation.zeros 27)
  else
    let x := member l cash fraction
    Frame s t dst 96 ∧ TickMemberActive.Fields t dst x ∧
      BytesAt t dst (TickLocationImage.locationBytes (Venue.Tick.atTick x width.toNat))

variable {s t : SvmState} {dst p r cash fraction width : Ptr} {l : Rivalt.Risk.Leg} {orders : Bool}
    (h : Inputs s dst p r width fraction l orders)

theorem zero (q : Ptr) : (q == 0) = true ↔ TickIndex.lots q = 0 := by
  have := q.toNat_lt
  simp only [TickIndex.lots,beq_iff_eq,← UInt64.toNat_inj,UInt64.toNat_zero]
  split <;> omega

include h in
theorem clearStep (ok : allowed cash fraction) :
    ∃ t, Cleared s t dst cash ∧ Tick.memberImage dst p r cash width s =
      branch dst p r (s.readU64 (p+57)) cash fraction width (s.readU32 (p+145)) t := by
  obtain ⟨u,op,out⟩ := TickMemberClear.run s h.space.endPos cash
  have endPos := h.endPos
  have above := h.above
  have addr : (p+145).toNat = p.toNat+145 := u64_add_ofNat_toNat_noWrap (k := 145) (by omega)
  have sp := h.space.above
  refine ⟨u,out,route op ok h.fractionWord rfl ?_ _ _⟩
  apply MemBytes.readU32_of_mem_eq (by omega)
  intro i lo hi
  exact out.frame.keep i (by omega) (by omega)

include h in
theorem decideLocation (ok : allowed cash fraction) :
    (LocationOK l cash fraction width orders → ∃ t,
      Tick.memberImage dst p r cash width s = .ok () t ∧ Image s t dst cash fraction width l orders) ∧
    (¬ LocationOK l cash fraction width orders → ∃ t, Tick.memberImage dst p r cash width s = .err 6021 t) := by
  obtain ⟨u,cleared,step⟩ := clearStep h ok
  rw [step,branch,h.pending]
  cases orders
  · simp only [Bool.false_eq_true,ite_false,zero,h.quantity,LocationOK,false_or]
    by_cases flat : l.q = 0
    · simp only [flat,ite_true,true_or,not_true_eq_false,false_implies,and_true,true_implies]
      refine ⟨u,rfl,cleared.whole,?_⟩
      simp only [flat,ite_true,ite_false,Bool.false_eq_true]
      exact ⟨cleared.frame,cleared.bytes⟩
    · obtain ⟨sep,words0,active⟩ := h.active rfl flat
      have f := cleared.frame
      have low := f.level
      obtain ⟨room,above,endPos⟩ := h.space
      have room' : Room u dst := ⟨by omega,by omega,endPos⟩
      obtain ⟨good,bad⟩ := TickMemberLive.decision room' (advance f sep) (words f sep words0)
        ok h.quantity active
      simp only [flat,ite_false,false_or]
      refine ⟨?_,bad⟩
      intro valid
      obtain ⟨v,done,out⟩ := good valid
      refine ⟨v,done,out.whole.trans cleared.whole,?_⟩
      simp only [flat,ite_false,Bool.false_eq_true]
      exact ⟨compose f out.frame,out.data,out.loc⟩
  · simp only [ite_true,LocationOK,true_or,not_true_eq_false,false_implies,and_true,true_implies]
    obtain ⟨f,data,whole⟩ := TickMemberClear.orders cleared h.space.endPos
    exact ⟨_,by simp only [Bind.bind,SolanaM.bind,storeU8,rawStoreU8,UInt64.add_zero];rfl,
      whole,f,data⟩

include h in
theorem decision (cash : Ptr) :
    let op := Tick.memberImage dst p r cash width s
    (¬ allowed cash fraction → op = .err 6009 s) ∧
    (allowed cash fraction → ¬ LocationOK l cash fraction width orders →
      ∃ t, op = .err 6021 t) ∧
    (∀ t, op = .ok () t → Image s t dst cash fraction width l orders) ∧
    ((∃ t, op = .ok () t) ↔ allowed cash fraction ∧ LocationOK l cash fraction width orders) := by
  have reject (no : ¬ allowed cash fraction) : Tick.memberImage dst p r cash width s = .err 6009 s :=
    invalid s dst p r cash width (by rw [h.fractionWord];exact no)
  have accepted (t : SvmState) (op : Tick.memberImage dst p r cash width s = .ok () t) :
      allowed cash fraction ∧ LocationOK l cash fraction width orders ∧
        Image s t dst cash fraction width l orders := by
    by_cases ok : allowed cash fraction
    · obtain ⟨pass,stop⟩ := decideLocation h ok
      by_cases fit : LocationOK l cash fraction width orders
      · obtain ⟨v,done,img⟩ := pass fit
        rw [op] at done
        cases done
        exact ⟨ok,fit,img⟩
      · obtain ⟨v,err⟩ := stop fit
        rw [op] at err
        contradiction
    · rw [reject ok] at op
      contradiction
  refine ⟨reject,fun ok => (decideLocation h ok).2,fun t op => (accepted t op).2.2,?_,?_⟩
  · rintro ⟨t,op⟩
    obtain ⟨a,b,_⟩ := accepted t op
    exact ⟨a,b⟩
  · rintro ⟨a,b⟩
    obtain ⟨t,op,_⟩ := (decideLocation h a).1 b
    exact ⟨t,op⟩

end Program.TickMemberImage
