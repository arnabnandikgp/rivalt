import PlacementCostCash

namespace Program.PlacementCostDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementCostCash (Enough measure)
open PlacementCostBound (amount slippage)
variable {s : SvmState} {p ix a cash prior : Ptr}

abbrev Terms (q l g : Nat) (reduce status : UInt8) :=
  0 < q ∧ q ≤ 100000000 ∧ 0 < l ∧ l ≤ 1000000000000000 ∧ 0 < g ∧ reduce = 0 ∧ status = 0

def preview (p q m l r c h f g : Ptr) (reduce status side : UInt8) (s : SvmState) :=
  if Terms q.toNat l.toNat g.toNat reduce status then measure p q m l r c h f (side == 1) s
  else .err 6012 s

theorem guard (q l g : Ptr) (reduce status : UInt8) :
    (q > 0 && q <= 100000000 && l > 0 && l <= 1000000000000000 &&
      g != 0 && reduce == 0 && status == 0) = true ↔
    Terms q.toNat l.toNat g.toNat reduce status := by
  simp only [Terms,Bool.and_eq_true,decide_eq_true_eq,bne_iff_ne,beq_iff_eq,
    gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,ne_eq,← UInt64.toNat_inj,
    show (0:Ptr).toNat = 0 by rfl,show (100000000:Ptr).toNat = 100000000 by rfl,
    show (1000000000000000:Ptr).toNat = 1000000000000000 by rfl]
  grind

theorem load :
    PlacementCost.flat p ix a cash prior s =
      preview p (s.readU64 (ix+68)) (s.readU64 (a+135)) (s.readU64 (ix+11))
        (s.readU16 (a+177)).toUInt64 cash prior (s.readU64 (ix+84)) (s.readU64 (ix+108))
        (s.mem (ix+10)) (s.mem (a+213)) (s.mem (ix+67)) s := by
  simp only [PlacementCost.flat,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU16,rawLoadU16,
    loadU8,rawLoadU8,SvmState.readU8,SolanaM.require,guard,preview]
  by_cases yes : Terms (s.readU64 (ix+68)).toNat (s.readU64 (ix+11)).toNat
      (s.readU64 (ix+108)).toNat (s.mem (ix+10)) (s.mem (a+213))
  · rw [ite_eq_left yes,ite_eq_left yes];rfl
  · rw [ite_eq_right yes,ite_eq_right yes];rfl

def Local (s t : SvmState) (p : Ptr) :=
  traceOf t = traceOf s ∧ t.stackSp = s.stackSp ∧
    ∀ z, WideMemory.Outside p z → t.mem z = s.mem z

theorem decision (s : SvmState) (p q m l r c h f g : Ptr) (reduce status side : UInt8)
    (fit : WideMemory.Fits p) (mark : m.toNat ≤ 1000000000000000) (rate : r.toNat ≤ 10000) :
    let risk := amount q.toNat m.toNat l.toNat r.toNat (side == 1)
    ∃ t, Local s t p ∧ preview p q m l r c h f g reduce status side s =
      if Terms q.toNat l.toNat g.toNat reduce status ∧ Enough c.toNat h.toNat risk f.toNat then
        .ok (UInt64.ofNat (h.toNat+risk+f.toNat)) t else .err 6012 t := by
  by_cases yes : Terms q.toNat l.toNat g.toNat reduce status
  · obtain ⟨t,out,calculate⟩ := PlacementCostCash.measured (s := s) (qty := q) (mark := m)
      (limit := l) (rate := r) (cash := c) (prior := h) (fee := f) (buy := side == 1)
      fit ⟨yes.2.1,mark,yes.2.2.2.1,rate⟩
    refine ⟨t,⟨out.quiet,out.level,out.keep⟩,?_⟩
    simp only [preview,eq_true yes,ite_true,true_and,calculate]
  · exact ⟨s,⟨rfl,rfl,fun _ _ => rfl⟩,by simp [preview,yes]⟩

end Program.PlacementCostDecision
