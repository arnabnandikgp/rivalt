import FillAmount
import RestingSplit

namespace Program.FillFee
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FillAmount (fee net price grossLimit)
variable {limit budget g : Ptr} {buy : Bool}

/-- Two basis points of gross, in the schema-7 financial scale.
Division is applied once after summing the charged legs. -/
def charge (g : Nat) := (g+4999)/5000

def proceeds (buy : Bool) (g : Nat) :=
  if buy then g + charge g else g - charge g

theorem exact (bound : g.toNat ≤ 1000000000000000) : (fee g).toNat = charge g.toNat := by
  rw [fee,UInt64.toNat_div,u64_add_toNat_noWrap (by change g.toNat+4999 < _;omega)]
  rfl

theorem rounded (n : Nat) : n ≤ 5000 * charge n ∧ 5000 * charge n < n + 5000 := by
  unfold charge
  omega

theorem least (n k : Nat) : charge n ≤ k ↔ n ≤ 5000*k := by
  have := rounded n
  omega

/-- Match the independent, scaled settlement definition in financial-core. -/
theorem scaled (n : Nat) :
    charge n = (2 * (n * 1000000000000) + 10000 * 1000000000000 - 1) /
      (10000 * 1000000000000) := by
  have := rounded n
  symm
  apply Nat.div_eq_of_lt_le <;> omega

theorem netValue (bound : g.toNat ≤ 1000000000000000) :
    (net buy g).toNat = proceeds buy g.toNat := by
  have eq := exact bound
  have := rounded g.toNat
  cases buy
  · exact (u64_sub_toNat_noWrap (a:=g) (b:=fee g) (by omega)).trans (by rw [eq];rfl)
  · exact (u64_add_toNat_noWrap (a:=g) (b:=fee g) (by omega)).trans (by rw [eq];rfl)

def permitted (buy : Bool) (g budget limit : Nat) :=
  charge g ≤ budget ∧ (if buy then proceeds buy g ≤ limit else limit ≤ proceeds buy g)

theorem priceIff (bound : g.toNat ≤ 1000000000000000) :
    price buy g budget limit = true ↔ permitted buy g.toNat budget.toNat limit.toNat := by
  cases buy <;> simp only [price,permitted,ite_true,ite_false,Bool.false_eq_true,
    Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,exact bound,netValue bound]

theorem grossIff :
    grossLimit buy g limit = true ↔
      if buy then g.toNat ≤ limit.toNat else limit.toNat ≤ g.toNat := by
  cases buy <;> simp [grossLimit,UInt64.le_iff_toNat_le]

end Program.FillFee
