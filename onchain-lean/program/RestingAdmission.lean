import RestingPrice

namespace Program.RestingAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (unit Row initial)
open RestingPrice (risk others eligible)
variable {pre post : List Row} {x : Row} {qty limit reserved fee : Int}
    {siblings cash fraction next generation prior : Int} {restricted reduceOnly : Bool}

abbrev cap : Int := 1000000000000000

def hold (pre post : List Row) (x : Row) (qty limit fee : Int) :=
  risk (others pre post) x qty limit + fee

/-- After validation of the legs, price, size, preview and direction.
Trader.extra_risk_reservation is zero in the clearing participant. -/
def reserve (cash fraction siblings : Int) (pre post : List Row) (x : Row)
    (qty limit fee generation : Int) (restricted reduceOnly : Bool) : Option Int :=
  let new := hold pre post x qty limit fee
  if 0 < generation ∧ 0 < fee ∧ 0 ≤ siblings ∧ siblings + new ≤ cash ∧
      (reduceOnly = true ∨ (restricted = false ∧
        (initial (pre ++ x::post) + new) * unit ≤
          eligible (cash*unit + fraction) siblings (pre ++ x::post)))
    then some (siblings + new) else none

theorem positive (ok : 0 < fee) : 0 < hold pre post x qty limit fee :=
  Int.add_pos_of_nonneg_of_pos (RestingPrice.nonnegative _) ok

theorem accepted :
    reserve cash fraction siblings pre post x qty limit fee generation restricted reduceOnly =
        some next ↔
    0 < generation ∧ 0 < fee ∧ 0 ≤ siblings ∧ next ≤ cash ∧
      next - siblings = hold pre post x qty limit fee ∧
      (reduceOnly = true ∨ (restricted = false ∧ initial (pre ++ x::post) * unit ≤
        eligible (cash*unit + fraction) next (pre ++ x::post))) := by
  unfold reserve
  dsimp only
  split
  · rename_i h
    rw [Option.some.injEq]
    simp only [eligible,unit] at *
    grind
  · rename_i no
    simp only [reduceCtorEq,false_iff,eligible,unit] at *
    grind

theorem bounded (h : reserve cash fraction siblings pre post x qty limit fee generation
      restricted reduceOnly = some next) (small : cash ≤ cap) :
    siblings < next ∧ next ≤ cap ∧ hold pre post x qty limit fee ≤ cap ∧
      risk (others pre post) x qty limit ≤ cap ∧ next < 2^64 := by
  obtain ⟨_,pos,sib,le,eq,_⟩ := accepted.mp h
  have charged := positive (pre := pre) (post := post) (x := x) (qty := qty) (limit := limit) pos
  unfold hold cap at *
  omega

theorem fundedAdmission (h : reserve cash fraction siblings pre post x qty limit fee generation
      restricted false = some next) :
    restricted = false ∧ initial (pre ++ x::post) * unit ≤
      eligible (cash*unit + fraction) next (pre ++ x::post) := by
  exact (accepted.mp h).2.2.2.2.2.resolve_left (by decide)

/-- A replacement can reuse the prior row's own hold. The resulting
balance still includes every sibling and the entire new fee. -/
theorem replace (covered : 0 ≤ prior ∧ prior ≤ reserved)
    (h : reserve cash fraction (reserved - prior) pre post x qty limit fee generation
      restricted reduceOnly = some next) :
    0 ≤ prior ∧ next + prior = reserved + hold pre post x qty limit fee ∧ reserved - prior + fee ≤ next ∧
      next ≤ cash := by
  obtain ⟨_,_,_,le,eq,_⟩ := accepted.mp h
  have := RestingPrice.nonnegative (x := x) (qty := qty) (limit := limit) (others pre post)
  unfold hold at *
  omega

end Program.RestingAdmission
