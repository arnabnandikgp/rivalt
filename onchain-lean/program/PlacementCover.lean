import PlacementBudget
import PlacementCostWire

namespace Program.PlacementCover
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementBudget (cover extra)
open CollectCeiling (charge)
open CollectSequence (bind refused)
variable {s : SvmState} {net cash total initial : Ptr} {restricted reduce : Bool}

abbrev Supported (cash total initial loss : Nat) (restricted reduce : Bool) :=
  reduce = true ∨ (restricted = false ∧ total+initial+loss ≤ cash)

def debit (s : SvmState) (p : Ptr) := charge (WideMemory.value s p) 1000000000000

theorem difference (old next : Ptr) :
    (extra old next).toNat = next.toNat - old.toNat := by
  unfold extra
  split
  · rename_i h
    exact u64_sub_toNat_noWrap (Nat.le_of_lt (UInt64.lt_iff_toNat_lt.mp h))
  · rename_i h
    rw [UInt64.lt_iff_toNat_lt] at h
    exact (Nat.sub_eq_zero_of_le (by omega : next.toNat ≤ old.toNat)).symm

theorem full (s : SvmState) (net cash total initial : Ptr)
    (le : total.toNat ≤ cash.toNat) (restricted reduce : Bool) :
    cover net cash total initial restricted reduce s =
      if Supported cash.toNat total.toNat initial.toNat (debit s net) restricted reduce
        then .ok total s else .err 6012 s := by
  cases reduce
  case true => simp [cover,Supported]
  case false =>
    have calculated : Collect.ceiling net 1000000000000 s =
        CollectCeiling.answer s (debit s net) :=
      CollectCeiling.read s net _ (by decide) (by decide)
    simp only [cover,Supported,Bool.false_eq_true,ite_false,false_or,Bool.and_eq_true,
      Bool.not_eq_true',decide_eq_true_eq,UInt64.le_iff_toNat_le,
      Bind.bind,SolanaM.bind,Pure.pure,SolanaM.pure,SolanaM.require,
      u64_sub_toNat_noWrap le]
    by_cases h : restricted = false ∧ initial.toNat ≤ cash.toNat-total.toNat
    · simp only [ite_eq_left h,SolanaM.pure,calculated,CollectCeiling.answer]
      have ok : initial.toNat ≤ (cash-total).toNat := by
        rw [u64_sub_toNat_noWrap le];exact h.2
      by_cases fits : debit s net < 2^64
      · simp only [ite_eq_left fits,UInt64.toNat_ofNat',Nat.mod_eq_of_lt fits,
          u64_sub_toNat_noWrap ok,u64_sub_toNat_noWrap le]
        by_cases test : debit s net ≤ cash.toNat-total.toNat-initial.toNat
        · rw [ite_eq_left test,ite_eq_left (by exact ⟨h.1,by omega⟩)];rfl
        · rw [ite_eq_right test,ite_eq_right (by omega)];rfl
      · have := cash.toNat_lt
        rw [ite_eq_right (by omega : ¬(restricted = false ∧
          total.toNat + initial.toNat + debit s net ≤ cash.toNat))]
        simp only [ite_eq_right fits]
    · rw [ite_eq_right h,ite_eq_right (by rintro ⟨a,b⟩;exact h ⟨a,by omega⟩)]
      rfl

end Program.PlacementCover
