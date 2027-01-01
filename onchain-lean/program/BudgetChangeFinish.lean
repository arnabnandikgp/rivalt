import BudgetChangeStore

namespace Program.BudgetChangeFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr)
open CollectSequence (bind)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

open BudgetChangeStore (post)
open BudgetChange (finish extra)
theorem scan (x n : Ptr) (s : SvmState) :
    BudgetChange.extra x n s = .err 2040 s ∨
    BudgetChange.extra x n s = .err 6000 s := by
  rw [BudgetChange.extra]
  split
  · exact .inr rfl
  next h =>
    obtain ⟨y,step⟩ : ∃ y, AccountView.nextCursor x s = .ok y s := by
      simp only [AccountView.nextCursor,Bind.bind,SolanaM.bind,rawLoadU8]
      split <;> exact ⟨_,rfl⟩
    simp only [Bind.bind,SolanaM.bind,step,rawLoadU8,SolanaM.require]
    by_cases bad : (s.readU8 y != 3) = false
    · simp only [bad,Bool.false_eq_true,ite_false]
      exact .inl rfl
    · have good : (s.readU8 y != 3) = true := by cases z : (s.readU8 y != 3) <;> simp_all
      simp only [good,ite_true]
      exact scan y (n-1) s
termination_by n.toNat
decreasing_by
  have h : n ≠ 0 := by assumption
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  rw [UInt64.toNat_sub_of_le,show (1:Ptr).toNat = 1 by rfl]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by change 1 ≤ n.toNat;omega)

theorem decision (row : BytesAt s (dataPtr p) data) (size : 76 ≤ data.length)
    (signed : BytesAt s ix msg) (width : msg.length = len.toNat) :
    finish p ix len count s =
      if 26 ≤ msg.length then
        if count = 4 then
          if capacity data msg then
            if advances data then .ok () (post s (dataPtr p) data msg) else .err 6010 s
          else .err 6011 s
        else if count ≤ 255 then extra p (count-4).toUInt8.toUInt64 s else .err 6000 s
      else .err Err.invalidInstructionData s := by
  have fits : 26 ≤ msg.length ↔ len ≥ 26 := by
    rw [width,ge_iff_le,UInt64.le_iff_toNat_le];rfl
  rw [finish]
  by_cases yes : 26 ≤ msg.length
  · have first : SolanaM.require (decide (len ≥ 26)) Err.invalidInstructionData s = .ok () s :=
      (require_ok_iff ..).mpr ⟨decide_eq_true (fits.mp yes),rfl⟩
    rw [bind first,ite_eq_left yes]
    by_cases exactCount : count = 4
    · rw [ite_eq_left (beq_iff_eq.mpr exactCount),ite_eq_left exactCount,
        BudgetChangeGate.step row signed yes size,BudgetChangeStore.saved]
    · rw [ite_eq_right (mt beq_iff_eq.mp exactCount),ite_eq_right exactCount]
      by_cases small : count ≤ 255
      · rw [ite_eq_left small,decide_eq_true small];rfl
      · rw [ite_eq_right small,decide_eq_false small];rfl
  · rw [ite_eq_right yes,decide_eq_false (mt fits.mpr yes)];rfl

theorem applied (row : BytesAt s (dataPtr p) data) (size : 76 ≤ data.length)
    (signed : BytesAt s ix msg) (width : msg.length = len.toNat) :
    finish p ix len count s = .ok () t ↔
    count = 4 ∧ 26 ≤ msg.length ∧ valid data msg ∧ t = post s (dataPtr p) data msg := by
  rw [decision row size signed width]
  constructor
  · intro op
    split at op
    · rename_i wide
      split at op
      · rename_i n
        split at op
        · rename_i cap
          split at op
          · rename_i step
            exact ⟨n,wide,⟨cap,step⟩,((SvmStep.ok.inj op).2).symm⟩
          · contradiction
        · contradiction
      · split at op
        · rcases scan p (count-4).toUInt8.toUInt64 s with e|e <;> rw [e] at op <;> contradiction
        · contradiction
    · contradiction
  · rintro ⟨n,wide,⟨cap,step⟩,rfl⟩
    rw [ite_eq_left wide,ite_eq_left n,ite_eq_left cap,ite_eq_left step]

end Program.BudgetChangeFinish
