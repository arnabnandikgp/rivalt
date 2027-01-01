import PlacementDraftSize

namespace Program.PlacementDraftTrade
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame Layout)
open PlacementClaim (Fields)
open PlacementCostModel (signed)
open PlacementDraft (short)
open Portfolio (Row quantum validLeg)
open WideMemory (value Fits Stored)
open WideDivide (pack)
open CollectSequence (bind)
variable {s t : SvmState} {p slot a q lots m : Ptr} {x : Row} {qty realized : Int} {buy : Bool}

theorem input (f : Fields s slot a x) :
    value s (slot+12) = pack x.leg.basis ∧ value s (slot+44) = pack x.leg.trading ∧
      value s (slot+60) = pack x.leg.funding ∧ value s (slot+28) = pack x.leg.checkpoint := by
  rw [← f.leg]
  exact ⟨CollectPending.packed _ _ rfl,CollectPending.packed _ _ rfl,
    CollectPending.packed _ _ rfl,CollectPending.packed _ _ rfl⟩

theorem basis (h : Space p) (layout : Layout p slot a) (f : Fields s slot a x)
    (stored : value s (p+48) = pack realized) (size : signed lots.toNat buy = qty)
    (m : Ptr) :
    WideOperation.Writes s (PlacementDraft.basis (p+16) (p+48) slot lots m buy) (p+16)
      (pack (x.leg.basis + qty*((m.toNat : Int)*quantum) + realized)) := by
  obtain ⟨u,op,gross⟩ := PlacementExecution.amount s (h.fit 1) lots m (!buy)
  have eq : (if !buy then -((lots.toNat : Int)*m.toNat) else (lots.toNat : Int)*m.toNat)
      * quantum = qty*((m.toNat : Int)*quantum) := by
    rw [← size]
    cases buy <;> simp [signed,Int.mul_assoc,Int.neg_mul]
  rw [eq] at gross
  have fr := h.step 1 gross
  obtain ⟨v,op2,cost⟩ := WideOperation.add u (h.fit 1) (p+16) (slot+12)
  have g : value u (p+16) = _ := gross.eq
  rw [g,(input (fr.fields layout f)).1,FundSigned.sum,Int.add_comm] at cost
  have before := gross.append cost
  obtain ⟨out,op3,write⟩ := WideOperation.add v (h.fit 1) (p+16) (p+48)
  have prior : value v (p+48) = pack realized := (before.other (h.fit 3) (h.sep 1 3)).trans stored
  have c : value v (p+16) = _ := cost.eq
  rw [c,prior,FundSigned.sum] at write
  erw [WideOperation.Writes,PlacementDraft.basis,bind op,bind op2]
  exact ⟨out,op3,before.append write⟩

theorem scope (h : Space p) (r : PlacementCloseRun.Result s t (p+48) (p+80) realized) :
    Frame s t p := by
  have a : (p+48).toNat = p.toNat+48 := h.pos 3 (by decide)
  have b : (p+80).toNat = p.toNat+80 := h.pos 5 (by decide)
  exact ⟨fun j outside => r.keep j (by unfold WideMemory.Outside inSpanNat;omega)
    (by unfold WideMemory.Outside inSpanNat;omega),r.level,r.quiet⟩

theorem run (h : Space p) (layout : Layout p slot a) (f : Fields s slot a x)
    (valid : validLeg x.leg = true) (old : q.toBitVec.toInt = x.leg.q)
    (size : signed lots.toNat buy = qty) (nonzero : qty ≠ 0) (m : Ptr) :
    let next := (PlacementPreview.proposed x qty ((m.toNat : Int)*quantum)).leg
    ∃ t, PlacementDraft.trading p slot q lots m buy s = .ok () t ∧ Frame s t p ∧
      value t (p+16) = pack next.basis ∧ value t (p+48) = pack next.trading := by
  have qeq := PlacementDraftSize.size q
  rw [old] at qeq
  have side := PlacementDraftSize.direction size nonzero
  have base : FundSigned.signed (value s (slot+12)) = x.leg.basis := by rw [← f.leg];rfl
  obtain ⟨u,op,d⟩ := PlacementCloseRun.run (h.fit 3) (h.fit 5) (h.sep 3 5) base valid
    qeq.1 qeq.2 side.1 nonzero side.2 m
  have fr := scope h d
  obtain ⟨v,op2,cost⟩ := basis h layout (fr.fields layout f) d.eq size m
  have kept := (cost.other (h.fit 3) (h.sep 1 3)).trans d.eq
  have changes := fr.thenDo (h.step 1 cost)
  obtain ⟨out,op3,w⟩ := WideOperation.add v (h.fit 3) (p+48) (slot+44)
  erw [kept,(input (changes.fields layout f)).2.1,FundSigned.sum,Int.add_comm] at w
  intro next
  erw [PlacementDraft.trading,PlacementDraft.close,bind op,bind op2]
  exact ⟨out,op3,changes.thenDo (h.step 3 w),(w.other (h.fit 1) (h.sep 3 1)).trans cost.eq,w.eq⟩

end Program.PlacementDraftTrade
