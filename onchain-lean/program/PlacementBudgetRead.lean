import PlacementBudgetModel

namespace Program.PlacementBudgetRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementBudgetModel (Terms Measures admission)
open PlacementBudgetResult (margin total Allow)
open PlacementCover (debit)
open PlacementWeights (weights)
open WideMemory (value)
open Portfolio (Row)
open PlacementPreview (proposed)
open RestingPrice (delta)
variable {s : SvmState} {p cash prior fee : Ptr} {pre post : List Row} {x : Row}
    {qty limit gen fraction : Int} {reduce restricted : Bool}

structure Inputs (s : SvmState) (p : Ptr) (pre post : List Row) (x : Row)
    (qty limit fraction : Int) : Prop where
  before : value s p = weights (pre ++ x::post)
  after : value s (p+16) = weights (pre ++ proposed x qty limit::post)
  change : value s (p+32) = (delta x qty limit).toNat
  net : value s (p+48) = PlacementLoss.net (pre ++ x::post) fraction

theorem quantities (ok : Terms cash.toNat prior.toNat fraction pre post x qty limit gen reduce)
    (h : Inputs s p pre post x qty limit fraction) :
    margin s p < 2^64 ∧ margin s (p+16) < 2^64 ∧ debit s (p+32) < 2^64 ∧
    Measures pre post x qty limit fraction (margin s p) (margin s (p+16))
      (debit s (p+32)) (debit s (p+48)) := by
  obtain ⟨len,old,next⟩ := PlacementWeights.lists ok.scope ok.valid
  obtain ⟨_,cap,eq⟩ := PlacementWeights.rounded old len
  obtain ⟨_,bound,eq2⟩ := PlacementWeights.rounded next (by simpa only [List.length_append,
    List.length_cons] using len)
  obtain ⟨_,fit,loss⟩ := PlacementLoss.change ok.scope
  unfold margin debit
  rw [h.before,h.after,h.change,h.net]
  exact ⟨cap,bound,fit,eq,eq2,loss,rfl⟩

def output (s : SvmState) : Option Int → SvmStep Ptr
  | some n => .ok (UInt64.ofNat n.toNat) s
  | none => .err 6012 s

/-- Only prevalidation and the four unrounded words are supplied.
The returned amount, refusal and unchanged state are all conclusions. -/
theorem run (ok : Terms cash.toNat prior.toNat fraction pre post x qty limit gen reduce)
    (h : Inputs s p pre post x qty limit fraction) (fee : Ptr) (restricted : Bool) :
    PlacementBudget.reserve p cash prior fee restricted reduce s =
      output s (PlacementPreview.reserve cash.toNat fraction prior.toNat pre post x
        qty limit fee.toNat gen restricted reduce) := by
  obtain ⟨a,b,d,m⟩ := quantities ok h
  rw [PlacementBudgetResult.calculate a b d]
  cases result : PlacementPreview.reserve cash.toNat fraction prior.toNat pre post x
      qty limit fee.toNat gen restricted reduce with
  | some n =>
    have ⟨approved,amount⟩ := (admission ok m _).mp result
    rw [ite_eq_left approved,amount,output,Int.toNat_natCast]
  | none =>
    rw [ite_eq_right (fun yes => by
      have pass := (admission (fee := fee.toNat) (restricted := restricted) ok m _).mpr ⟨yes,rfl⟩
      rw [result] at pass
      contradiction)]
    rfl

end Program.PlacementBudgetRead
