import PlacementLoss

namespace Program.PlacementBudgetModel
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row initial unit)
open PlacementPreview (dimensions proposed previewOK reserve)
open PlacementBudgetResult (total Allow)
open RestingPrice (delta eligible)
variable {x : Row} {pre post : List Row} {cash prior fee old next change loss : Nat}
    {qty limit gen fraction : Int} {restricted reduce : Bool}

structure Terms (cash prior : Nat) (fraction : Int) (pre post : List Row) (x : Row)
    (qty limit gen : Int) (reduce : Bool) : Prop where
  scope : dimensions (pre ++ x::post) cash fraction prior qty limit = true
  valid : previewOK x qty limit = true
  direction : reduce = true → x.leg.q*qty < 0 ∧ qty.natAbs ≤ x.leg.q.natAbs
  generation : 0 < gen

structure Measures (pre post : List Row) (x : Row) (qty limit fraction : Int)
    (old next change loss : Nat) : Prop where
  before : (old : Int) = initial (pre ++ x::post)
  after : (next : Int) = initial (pre ++ proposed x qty limit::post)
  increase : (change : Int) = Rivalt.Cash.atoms (delta x qty limit)
  existing : loss = CollectCeiling.charge (PlacementLoss.net (pre ++ x::post) fraction)
    1000000000000

theorem amount (m : Measures pre post x qty limit fraction old next change loss)
    (prior fee : Nat) :
    (total prior fee old next change : Int) - prior =
      RestingAdmission.hold pre post x qty limit fee := by
  have a := m.before
  have b := m.after
  rw [RestingPrice.margin] at a b
  unfold PlacementPreview.proposed RestingPrice.preview Rivalt.Risk.trade at b
  simp only [Portfolio.requirement] at b
  simp only [total,Int.natCast_add,RestingAdmission.hold,RestingPrice.risk,RestingPrice.extra]
  have c := m.increase
  omega

theorem admission (ok : Terms cash prior fraction pre post x qty limit gen reduce)
    (m : Measures pre post x qty limit fraction old next change loss) (held : Int) :
    reserve cash fraction prior pre post x qty limit fee gen restricted reduce = some held ↔
      Allow cash prior fee old next change loss restricted reduce ∧
      held = (total prior fee old next change : Int) := by
  have dimensionsOk := ok.scope
  simp only [dimensions,Bool.and_eq_true,decide_eq_true_eq,RestingAdmission.cap] at dimensionsOk
  have cap : cash ≤ 1000000000000000 := by omega
  have support (n : Nat) :
      n+old+loss ≤ cash ↔ initial (pre ++ x::post)*unit ≤
        eligible ((cash : Int)*unit+fraction) n (pre ++ x::post) := by
    rw [← m.before,← PlacementLoss.covered _ _ _ _ _ (by omega),← m.existing]
    omega
  have eq := amount m prior fee
  rw [PlacementPreview.reserveIff,RestingAdmission.accepted]
  simp only [ok.scope,ok.valid,and_iff_right ok.direction,ok.generation,Int.natCast_nonneg,true_and,
    Allow,PlacementCover.Supported,cap,support]
  constructor
  · rintro ⟨pos,le,same,allowed⟩
    have e : held = (total prior fee old next change : Int) := by omega
    rw [e] at allowed
    exact ⟨⟨by omega,by omega,allowed⟩,e⟩
  · rintro ⟨⟨pos,le,allowed⟩,rfl⟩
    exact ⟨by omega,by omega,eq,allowed⟩

end Program.PlacementBudgetModel
