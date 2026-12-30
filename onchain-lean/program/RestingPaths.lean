import RestingSettle

namespace Program.RestingPaths
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRights (Claim)
open RestingCalc (share applyFill)
open RestingShare (due)
open RestingFill (Eligible lock remainingFee)
variable {s t : SvmState} {old amount risk placed : UInt64} {n a : Nat} {two : Claim}
    {fee quantity charge remaining expected : UInt64} {partialOK : Bool}
    {generation current rev initial total : UInt64}

/-- Compare the last step of two successive partial fills with a
single fill for the same total lots and fees. In both expressions
the first two arguments are the original placement. -/
theorem same (placed initial available budget first second fee1 fee2 : Nat)
    (fits : first + second ≤ available) (positive : 0 < second) :
    lock placed initial (available - first) (remainingFee (available - first) budget fee1)
      second fee2 =
    lock placed initial available budget (first + second) (fee1 + fee2) := by
  have live : available - first ≠ 0 := by omega
  simp only [lock,remainingFee,ite_eq_right live,Nat.sub_sub]

theorem basis (op : applyFill generation current rev expected placed initial remaining risk fee
    quantity charge total partialOK s = .ok amount t)
    (bound : placed.toNat ≤ 100000000)
    (formed : risk.toNat = due initial.toNat remaining.toNat placed.toNat) :
    amount.toNat + charge.toNat ≤ total.toNat ∧
    total.toNat - (risk.toNat + fee.toNat) ≤ amount.toNat ∧
    (quantity = remaining → amount.toNat = total.toNat - (risk.toNat + fee.toNat)) := by
  obtain ⟨⟨_,valid,eligible,eq⟩,_⟩ := (RestingSettle.complete bound).mp op
  have old := valid.2.2
  have conserved := RestingSettle.noGrowth eligible formed
  refine ⟨by omega,by omega,?_⟩
  intro full
  rw [eq,RestingSettle.final eligible full,Nat.add_zero]

/-- A fully funded initialized share can never require a wider
aggregate when a chunk consumes an allowed positive fee. -/
theorem admitted (bound : placed.toNat ≤ 100000000)
    (formed : risk.toNat = due initial.toNat remaining.toNat placed.toNat)
    (valid : RestingRelease.Allowed rev expected risk fee total)
    (eligible : Eligible placed remaining fee quantity charge partialOK) :
    ∃ amount, applyFill generation generation rev expected placed initial remaining risk fee
      quantity charge total partialOK s = .ok amount s := by
  let n := total.toNat - (risk.toNat + fee.toNat) +
    lock placed.toNat initial.toNat remaining.toNat fee.toNat quantity.toNat charge.toNat
  have fits : n < 2^64 := by
    unfold n
    have old := valid.2.2
    have conserved := RestingSettle.noGrowth eligible formed
    have top := total.toNat_lt
    omega
  exact ⟨UInt64.ofNat n,(RestingSettle.complete bound).mpr
    ⟨⟨rfl,valid,eligible,by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fits]⟩,rfl⟩⟩

end Program.RestingPaths
