import PlacementCover

namespace Program.PlacementBudgetResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementBudget (finish extra reserve)
open PlacementCover (Supported debit)
open PlacementCostCash (Enough)
open CollectSequence (bind refused)
open CollectCeiling (charge)
variable {s : SvmState} {p cash prior fee old next change : Ptr} {restricted reduce : Bool}

def total (prior fee old next change : Nat) := prior+(next-old)+fee+change

abbrev Allow (cash prior fee old next change loss : Nat) (restricted reduce : Bool) :=
  let n := total prior fee old next change
  cash ≤ 1000000000000000 ∧ fee > 0 ∧ n ≤ cash ∧ Supported cash n old loss restricted reduce

theorem applyCharge (s : SvmState) (p cash prior fee old next change : Ptr)
    (restricted reduce : Bool) :
    finish p cash prior fee old next change restricted reduce s =
      if Allow cash.toNat prior.toNat fee.toNat old.toNat next.toNat change.toNat
          (debit s (p+48)) restricted reduce then
        .ok (UInt64.ofNat (total prior.toNat fee.toNat old.toNat next.toNat change.toNat)) s
      else .err 6012 s := by
  let n := prior.toNat + (next.toNat-old.toNat) + fee.toNat
  have step := PlacementCostCash.run s cash prior (extra old next) fee
  rw [PlacementCover.difference] at step
  unfold finish Allow total
  dsimp only
  by_cases enough : Enough cash.toNat prior.toNat (next.toNat-old.toNat) fee.toNat
  · rw [ite_eq_left enough] at step
    rw [bind step]
    obtain ⟨limit,positive,small⟩ := enough
    have le : n ≤ cash.toNat := small
    have word : (UInt64.ofNat n).toNat = n := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    have sub : (cash-UInt64.ofNat n).toNat = cash.toNat-n := by
      rw [u64_sub_toNat_noWrap (by omega),word]
    by_cases funded : n + change.toNat ≤ cash.toNat
    · have guard : SolanaM.require (change <= cash-UInt64.ofNat n) 6012 s = .ok () s := by
        simp only [SolanaM.require,decide_eq_true_eq,UInt64.le_iff_toNat_le,sub,
          ite_eq_left (show change.toNat ≤ cash.toNat-n by omega)]
        rfl
      rw [bind guard]
      have sum : UInt64.ofNat n + change = UInt64.ofNat (n + change.toNat) := by simp
      have cap : (UInt64.ofNat (n+change.toNat)).toNat = n+change.toNat :=
        UInt64.toNat_ofNat'.trans (Nat.mod_eq_of_lt (by omega))
      rw [sum,PlacementCover.full s _ _ _ _ (by omega),cap]
      unfold n at funded ⊢
      simp only [limit,positive,funded,true_and]
    · have guard : SolanaM.require (change <= cash-UInt64.ofNat n) 6012 s = .err 6012 s := by
        simp only [SolanaM.require,decide_eq_true_eq,UInt64.le_iff_toNat_le,sub,
          ite_eq_right (show ¬change.toNat ≤ cash.toNat-n by omega)]
        rfl
      rw [refused guard,ite_eq_right (fun ok => funded ok.2.2.1)]
  · rw [ite_eq_right enough] at step
    rw [refused step,ite_eq_right (by
      rintro ⟨limit,positive,small,_⟩
      exact enough ⟨limit,positive,by omega⟩)]

def margin (s : SvmState) (p : Ptr) := charge (WideMemory.value s p) 10000000000

theorem calculate (a : margin s p < 2^64) (b : margin s (p+16) < 2^64)
    (d : debit s (p+32) < 2^64) (cash prior fee : Ptr) (restricted reduce : Bool) :
    reserve p cash prior fee restricted reduce s =
      if Allow cash.toNat prior.toNat fee.toNat (margin s p) (margin s (p+16))
          (debit s (p+32)) (debit s (p+48)) restricted reduce then
        .ok (UInt64.ofNat (total prior.toNat fee.toNat (margin s p)
          (margin s (p+16)) (debit s (p+32)))) s
      else .err 6012 s := by
  have before : Collect.ceiling p 10000000000 s = .ok (UInt64.ofNat (margin s p)) s :=
    PlacementCostBound.value (by decide) (by decide) rfl a
  have after : Collect.ceiling (p+16) 10000000000 s = .ok (UInt64.ofNat (margin s (p+16))) s :=
    PlacementCostBound.value (by decide) (by decide) rfl b
  have loss : Collect.ceiling (p+32) 1000000000000 s = .ok (UInt64.ofNat (debit s (p+32))) s :=
    PlacementCostBound.value (by decide) (by decide) rfl d
  rw [reserve,bind before,bind after,bind loss,applyCharge,
    UInt64.toNat_ofNat',Nat.mod_eq_of_lt a,UInt64.toNat_ofNat',Nat.mod_eq_of_lt b,
    UInt64.toNat_ofNat',Nat.mod_eq_of_lt d]

end Program.PlacementBudgetResult
