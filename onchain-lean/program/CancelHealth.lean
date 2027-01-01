import PlacementMark

namespace Program.CancelHealth
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row quantum unit)
open PlacementPreview (sound)
open CollectContribution (gross price)
variable {x : Row} {xs : List Row} {cash : Nat}

def claim (x : Row) := Rivalt.Risk.claim x.leg x.price x.index

def maintenance (x : Row) := (x.leg.q.natAbs : Int) * x.price * x.maintenance

def equity (cash : Nat) (xs : List Row) := (cash : Int)*unit + (xs.map claim).sum

def exposed (xs : List Row) := xs.any fun x => x.leg.q != 0

/-- The Rust normal maintenance test on a complete, validated set of
positions. A flat portfolio needs strictly negative equity. The caller
checks coverage, session, cash and reservation bounds separately. -/
def breach (cash : Nat) (xs : List Row) :=
  equity cash xs * 10000 - (xs.map maintenance).sum ≤ 0 ∧
  (exposed xs = true ∨ equity cash xs < 0)

def weight (x : Row) := gross x * x.maintenance.toNat
def weights (xs : List Row) := (xs.map weight).sum

theorem row (ok : sound x = true) :
    weight x ≤ 10^27 ∧ (weight x : Int)*quantum = maintenance x := by
  obtain ⟨leg,rates⟩ := PlacementPreview.soundIff.mp ok
  have size := ((CollectLeg.valid _).mp leg).1
  simp only [CollectRow.Rates,Portfolio.priceLimit,quantum] at rates
  have cap : price x ≤ 10^15 := by unfold price;omega
  have eq : (price x : Int) * quantum = x.price := by unfold price quantum;omega
  have rate : (x.maintenance.toNat : Int) = x.maintenance := by omega
  have bound := Nat.mul_le_mul (Nat.mul_le_mul size cap) (by omega : x.maintenance.toNat ≤ 10000)
  refine ⟨bound,?_⟩
  rw [weight,gross,maintenance,Int.natCast_mul,Int.natCast_mul,rate,
    Int.mul_assoc,Int.mul_comm x.maintenance,← Int.mul_assoc,
    Int.mul_assoc (x.leg.q.natAbs : Int) _ quantum,eq]

theorem many (ok : ∀ x ∈ xs, sound x = true) :
    weights xs ≤ xs.length * 10^27 ∧ (weights xs : Int)*quantum = (xs.map maintenance).sum ∧
    ((xs.map claim).sum).natAbs ≤ xs.length * (5*10^32) := by
  induction xs with
  | nil => simp [weights]
  | cons x xs ih =>
    obtain ⟨cap,eq⟩ := row (ok x (by simp))
    have cl : (claim x).natAbs ≤ 5*10^32 := (PlacementMark.limits (ok x (by simp))).1
    obtain ⟨small,all,prior⟩ := ih (fun a h => ok a (by simp [h]))
    rw [show weights (x::xs) = weight x + weights xs by simp [weights],
      Int.natCast_add,Int.add_mul,eq,all,List.length_cons,List.map_cons,List.sum_cons,
      List.map_cons,List.sum_cons]
    exact ⟨by omega,rfl,by omega⟩

/-- The comparison can be made in index ticks without dividing equity,
rounding maintenance or taking an absolute value of a loss. -/
theorem exactTest (ok : ∀ x ∈ xs, sound x = true) :
    breach cash xs ↔ equity cash xs < 0 ∨
      (exposed xs = true ∧ equity cash xs ≤ (weights xs : Int)*100) := by
  rw [breach,← (many ok).2.1,quantum]
  cases exposed xs <;> simp <;> omega

theorem range (ok : ∀ x ∈ xs, sound x = true) (len : xs.length ≤ 16) (cap : cash ≤ 10^15) :
    (equity cash xs).natAbs < 2^127 ∧ weights xs * 100 < 2^127 ∧
    (equity cash xs * 10000).natAbs < 2^127 ∧
    (equity cash xs * 10000 - (xs.map maintenance).sum).natAbs < 2^127 := by
  obtain ⟨bound,eq,claims⟩ := many ok
  rw [← eq,quantum,equity,unit]
  omega

theorem flat (ok : ∀ x ∈ xs, sound x = true) (none : exposed xs = false) :
    breach cash xs ↔ equity cash xs < 0 := by
  simp [exactTest ok,none]

end Program.CancelHealth
