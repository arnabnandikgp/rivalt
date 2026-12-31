import PlacementPositionResult

namespace Program.PlacementDraftCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame Layout)
open PlacementClaim (Fields)
open PlacementCostModel (signed)
open PlacementDraftBounds (Request)
open PlacementDraft (post short)
open PlacementPreview (proposed previewOK)
open Portfolio (Row quantum validLeg)
open CollectSequence (bind)
variable {s : SvmState} {p slot a lots m : Ptr} {x : Row} {qty : Int} {buy : Bool}

theorem valid (x : Row) (qty limit : Int) :
    validLeg (proposed x qty limit).leg = previewOK x qty limit := by
  apply Bool.eq_iff_iff.mpr
  rw [previewOK,Bool.and_eq_true]
  exact ⟨fun ok => ⟨((CollectLeg.valid _).mp ok).2.2.1,ok⟩,fun ok => ok.2⟩

structure Effort (s t : SvmState) (p : Ptr) : Prop where
  level : t.stackSp.toNat ≤ s.stackSp.toNat
  use : s.stackSp.toNat ≤ t.stackSp.toNat+48
  keep : ∀ j : Ptr, p.toNat+96 ≤ j.toNat → t.mem j = s.mem j
  quiet : traceOf t = traceOf s

theorem run (h : Space p) (layout : Layout p slot a) (f : Fields s slot a x)
    (room : 48 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ p.toNat)
    (req : Request x qty m.toNat) (size : signed lots.toNat buy = qty) :
    ∃ t, Effort s t p ∧ PlacementDraft.check p slot a lots m buy s =
      if previewOK x qty ((m.toNat : Int)*quantum) then .ok () t else .err 6012 t := by
  let q := s.readU64 (slot+4)
  let next := post q lots buy
  have old : q.toBitVec.toInt = x.leg.q := by rw [← f.leg];rfl
  obtain ⟨u,op,fr,out,result⟩ := PlacementDraftRead.run h layout f req old size
  have pos : (p+4).toNat = p.toNat+4 := by
    unfold Space at h
    exact u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
  have space : CollectMagnitudes.Space u (p+4) := by
    unfold Space at h
    refine ⟨?_,?_,by omega⟩
    · rw [fr.level];exact room
    · rw [fr.level];omega
  have qeq : (CollectLeg.leg u (p+4)).q = next.toBitVec.toInt := by
    simp only [CollectLeg.leg,UInt64.add_assoc,show (4:Ptr)+4 = 8 by rfl,out]
    rfl
  have side := PlacementDraftSize.size next
  rw [← qeq] at side
  obtain ⟨t,k,small,frame,checked⟩ := PlacementPositionResult.all space side.1 side.2
  rw [result,valid] at checked
  have level := frame.level
  rw [fr.level] at level
  have get : loadU64 slot 4 s = .ok q s := rfl
  refine ⟨t,⟨by omega,by omega,fun j hi => (frame.keep j (by rw [fr.level];omega)).trans
    (fr.tail.keep j hi),frame.trace.trans fr.quiet⟩,?_⟩
  rw [PlacementDraft.check,bind get,bind op]
  exact checked

end Program.PlacementDraftCheck
