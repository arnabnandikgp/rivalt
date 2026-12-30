import Release
import TickProof
import CollectAdmission
import CollectDistribution

namespace Program.ReleasePayment
open LeanSVM LeanSVM.Verify Venue Wire CashWire Portfolio CollectAdmission CollectDistribution

/-! A release settles one position before crediting the parent. The
parent limit is checked after tick preparation. Keep that ordering
explicit rather than assuming both account writes can commit. -/
def credit (x : Row) := paymentAt (debt [x]).toNat 0 x

theorem single (x : Row) :
    collections [x] = [credit x] := by
  have step := CollectCharge.row (debt [x]).toNat 0 x []
  rw [Int.toNat_of_nonneg (nonnegative [x])] at step
  simp only [Int.natCast_zero] at step
  rw [collections,step]
  rfl

variable {s t : SvmState} {ctx cash held n dest a : Ptr} {x : Row}
    {out : Venue.Release.Payment} {v : Int}

theorem base (ok : Portfolio.plan cash.toNat held.toNat n.toNat [x] = some (v,[credit x])) :
    0 ≤ v ∧ v ≤ (cash.toNat : Int) ∧ (UInt64.ofNat v.toNat).toNat = v.toNat ∧
    0 < n.toNat ∧ n.toNat ≤ v.toNat ∧ v.toNat ≤ Custody.limit.toNat := by
  obtain ⟨cap,_,pos,_,_,_,_,_,_⟩ := Portfolio.admission.mp ok
  have allowed := Portfolio.funded ok
  have charge := (CollectCeiling.whole (debt [x]).toNat).1
  rw [Int.toNat_of_nonneg (nonnegative _)] at charge
  have eq := (Portfolio.admission.mp ok).2.2.2.2.2.2.2.1
  have lo := allowed.1
  change (cash.toNat : Int) ≤ 1000000000000000 at cap
  have bound : Custody.limit.toNat = 1000000000000000 := rfl
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  omega

theorem parent (ok : Portfolio.plan cash.toNat held.toNat n.toNat [x] = some (v,[credit x]))
    (dest : Ptr) :
    Transfer.move Custody.limit (UInt64.ofNat v.toNat) dest n =
      if dest ≤ 1000000000000000-n then some (UInt64.ofNat v.toNat-n,dest+n) else none := by
  obtain ⟨_,_,eq,pos,source,bound⟩ := base ok
  have fit : n ≤ Custody.limit := UInt64.le_iff_toNat_le.mpr (by omega)
  have go : Transfer.allowed Custody.limit (UInt64.ofNat v.toNat) dest n = true ↔
      dest ≤ 1000000000000000-n := by
    change _ ↔ dest ≤ Custody.limit-n
    simp only [Transfer.allowed,Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
      UInt64.lt_iff_toNat_lt,UInt64.toNat_zero,eq,UInt64.toNat_sub_of_le _ _ fit]
    by_cases h : dest ≤ Custody.limit
    · rw [UInt64.toNat_sub_of_le _ _ h]
      omega
    · rw [UInt64.le_iff_toNat_le] at h
      omega
  simp only [Transfer.move,go]

theorem rule :
    Venue.Release.payment cash dest held n x = some out ↔
      ∃ v, Portfolio.plan cash.toNat held.toNat n.toNat [x] = some (v,[credit x]) ∧
        dest ≤ 1000000000000000-n ∧
        out = ⟨UInt64.ofNat v.toNat-n,dest+n,credit x⟩ := by
  cases plan : Portfolio.plan cash.toNat held.toNat n.toNat [x] with
  | none => simp [Venue.Release.payment,plan]
  | some z =>
    obtain ⟨w,cs⟩ := z
    have eq := (Portfolio.admission.mp plan).2.2.2.2.2.2.2.2
    rw [single] at eq
    subst cs
    obtain ⟨lo,hi,_⟩ := base plan
    by_cases h : dest ≤ 1000000000000000-n <;>
      simp [Venue.Release.payment,plan,lo,hi,guard,parent plan,h] <;> exact eq_comm

theorem decision (totals : Totals s ctx [x]) :
    Venue.Release.payment cash dest held n x = some out ↔
      ∃ available, Collect.admit ctx cash held n s = .ok available s ∧
        dest ≤ 1000000000000000-n ∧ out = ⟨available-n,dest+n,credit x⟩ := by
  rw [rule,CollectAdmission.decision totals]
  cases plan : Portfolio.plan cash.toNat held.toNat n.toNat [x] with
  | none => simp
  | some z =>
    obtain ⟨v,cs⟩ := z
    have eq := (Portfolio.admission.mp plan).2.2.2.2.2.2.2.2
    rw [single] at eq
    subst cs
    simp

end Program.ReleasePayment
