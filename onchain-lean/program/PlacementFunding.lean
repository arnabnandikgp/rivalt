import PlacementPreview

namespace Program.PlacementFunding
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row initial unit sorted validLeg)
open PlacementPreview (dimensions previewOK proposed reserve sound soundIff)
open RestingAdmission (cap)
open RestingPrice (eligible)
open Rivalt.Cash (atoms)
variable {pre post : List Row} {x : Row} {cash fraction held qty limit fee generation next : Int}
    {restricted reduce : Bool}

/-- Full before-and-after calculation, including the second rounding
on additional loss. Positive claims never increase eligible funds. -/
def increase (funded held : Int) (before after : List Row) : Int :=
  max 0 (initial after - initial before) +
    atoms (max 0 (eligible funded held before - eligible funded held after))

def Required (cash fraction held : Int) (pre post : List Row) (x : Row)
    (qty limit fee generation : Int) (restricted reduce : Bool) (next : Int) :=
  let before := pre ++ x::post
  let after := pre ++ proposed x qty limit::post
  let funds := cash*unit+fraction
  dimensions before cash fraction held qty limit = true ∧
    previewOK x qty limit = true ∧
    (reduce = true → x.leg.q*qty < 0 ∧ qty.natAbs ≤ x.leg.q.natAbs) ∧
    0 < generation ∧ 0 < fee ∧ 0 ≤ held ∧ next ≤ cash ∧
    next - held = increase funds held before after + fee ∧
    (reduce = true ∨ (restricted = false ∧ initial before * unit ≤ eligible funds next before))

theorem decision :
    reserve cash fraction held pre post x qty limit fee generation restricted reduce = some next ↔
    Required cash fraction held pre post x qty limit fee generation restricted reduce next := by
  rw [PlacementPreview.reserveIff,RestingAdmission.accepted]
  simp only [Required,increase,proposed,RestingPrice.exactRisk,RestingAdmission.hold]

variable (ok : reserve cash fraction held pre post x qty limit fee generation restricted reduce = some next)
include ok

theorem full :
    (pre ++ x::post).length ≤ 16 ∧
    (pre ++ x::post).Pairwise (fun a b => a.market < b.market) ∧
    (∀ a ∈ pre ++ x::post, validLeg a.leg = true ∧ CollectRow.Rates a) ∧
    validLeg (proposed x qty limit).leg = true := by
  obtain ⟨bounds,changed,_⟩ := PlacementPreview.reserveIff.mp ok
  simp only [dimensions,previewOK,Bool.and_eq_true,decide_eq_true_eq,List.all_eq_true,
    soundIff,Portfolio.sorted_iff] at bounds changed
  exact ⟨bounds.1.1.2,bounds.1.2,bounds.2,changed.2⟩

theorem bounded :
    held < next ∧ next ≤ cap ∧ next < 2^64 ∧
    0 ≤ next - held - fee ∧ next - held - fee ≤ cap ∧
    next - held - fee = increase (cash*unit+fraction) held
      (pre ++ x::post) (pre ++ proposed x qty limit::post) := by
  obtain ⟨bounds,_,_,allowed⟩ := PlacementPreview.reserveIff.mp ok
  have small : cash ≤ cap := by
    simp only [dimensions,Bool.and_eq_true,decide_eq_true_eq] at bounds
    exact (by omega)
  obtain ⟨lt,cap1,_,cap2,fit⟩ := RestingAdmission.bounded allowed small
  have nonneg := RestingPrice.nonnegative (x := x) (qty := qty) (limit := limit)
    (RestingPrice.others pre post)
  have eq := (RestingAdmission.accepted.mp allowed).2.2.2.2.1
  simp only [RestingAdmission.hold] at eq
  simp only [increase,proposed,RestingPrice.exactRisk]
  omega

end Program.PlacementFunding
