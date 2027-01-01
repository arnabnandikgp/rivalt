import PlacementGate
import PlacementPreviewFold

namespace Program.PlacementGateTerms
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementGate (terms allowed)
open Portfolio (Row unit quantum sorted within priceLimit)
open PlacementCostModel (signed)
open PlacementPreview (dimensions sound)
variable {s : SvmState} {xs : List Row} {old cash frac prior q l gen : Ptr}
    {qty : Int} {buy reduce : Bool}

structure Rows (xs : List Row) : Prop where
  len : xs.length ≤ 16
  ordered : sorted xs = true
  checked : xs.all sound = true

theorem size (q : Ptr) (buy : Bool) :
    (signed q.toNat buy).natAbs = q.toNat := by cases buy <;> simp [signed]

theorem scalar (ok : Rows xs) (cash frac prior q l gen : Ptr) (buy : Bool) :
    terms cash frac prior q l gen = true ↔
    dimensions xs cash.toNat frac.toNat prior.toNat (signed q.toNat buy)
      ((l.toNat : Int)*quantum) = true ∧ 0 < gen.toNat := by
  simp only [terms,dimensions,within,unit,quantum,priceLimit,RestingAdmission.cap,
    Bool.and_eq_true,Bool.or_eq_true,ok.len,ok.ordered,ok.checked,decide_eq_true_eq,beq_iff_eq,
    bne_iff_ne,UInt64.le_iff_toNat_le,gt_iff_lt,UInt64.lt_iff_toNat_lt,← UInt64.toNat_inj,
    UInt64.toNat_zero,show (1000000000000000:Ptr).toNat = 1000000000000000 by rfl,
    show (1000000000000:Ptr).toNat = 1000000000000 by rfl,
    show (100000000:Ptr).toNat = 100000000 by rfl]
  cases buy <;> simp only [signed,Bool.false_eq_true,ite_true,ite_false,and_true] <;> omega

theorem direction (old q : Ptr) (buy reduce : Bool)
    (pos : signed q.toNat buy ≠ 0) :
    allowed old q buy reduce = true ↔
      (reduce = true → old.toBitVec.toInt * signed q.toNat buy < 0 ∧
        (signed q.toNat buy).natAbs ≤ old.toBitVec.toInt.natAbs) := by
  obtain ⟨n,sign⟩ := PlacementDraftSize.size old
  have side := (PlacementDraftSize.direction (lots:=q) (buy:=buy) rfl pos).2
  have cross := PlacementExecution.crossing n sign pos side
  cases reduce
  · simp [allowed]
  · simp only [allowed,Bool.not_true,Bool.false_or,true_implies,Bool.and_eq_true,
      decide_eq_true_eq,UInt64.le_iff_toNat_le,n,size]
    rw [← cross,Bool.and_eq_true]

theorem guard (ok : Rows xs) (s : SvmState) (slot cash frac prior q l gen : Ptr)
    (buy reduce : Bool) :
    let old := (s.readU64 (slot+4)).toBitVec.toInt
    let qty := signed q.toNat buy
    PlacementGate.check slot cash frac prior q l gen buy reduce s =
      if dimensions xs cash.toNat frac.toNat prior.toNat qty ((l.toNat : Int)*quantum) = true ∧
          0 < gen.toNat ∧ (reduce = true → old*qty < 0 ∧ qty.natAbs ≤ old.natAbs)
        then .ok () s else .err 6012 s := by
  intro old qty
  have gate := scalar ok cash frac prior q l gen buy
  simp only [PlacementGate.check,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,SolanaM.require,gate]
  by_cases good : dimensions xs cash.toNat frac.toNat prior.toNat qty
      ((l.toNat : Int)*quantum) = true ∧ 0 < gen.toNat
  · have nz : qty ≠ 0 := by
      have facts := good.1
      simp only [dimensions,Bool.and_eq_true,bne_iff_ne] at facts
      exact facts.1.1.1.1.1.1.1.2
    have test := direction (s.readU64 (slot+4)) q buy reduce nz
    rw [ite_eq_left good]
    simp only [SolanaM.pure,test,good.1,good.2,true_and]
    unfold old qty
    split <;> rfl
  · rw [ite_eq_right good,ite_eq_right (by rintro ⟨a,b,_⟩;exact good ⟨a,b⟩)]
    rfl

end Program.PlacementGateTerms
