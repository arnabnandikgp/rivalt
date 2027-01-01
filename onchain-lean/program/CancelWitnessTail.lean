import CancelWitnessScan
import CancelGate

namespace Program.CancelWitnessTail
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame)
open CollectSequence (bind refused)
open CancelWitness (access witnesses)
open CancelWitnessScan (Free)
open BankReleaseTail (Fresh flag)
open scoped Classical
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {used : Nat}

def Clean (xs : List SerializedAccSpec) := Free xs 6 (xs.length-7)

/-- First error for the remaining-account checks. The count includes
the seven fixed accounts and the first scan is independent of capacity. -/
noncomputable def result (xs : List SerializedAccSpec) (t : SvmState) : SvmStep Ptr :=
  if Clean xs then
    if xs.length ≤ 71 then
      if Fresh xs then .ok (flag xs) t else .err 6008 t
    else .err 6011 t
  else .err 2040 t

variable (h : BankObserved.Input s p xs len) (fr : Frame s t used) (lo : 7 ≤ xs.length)
include h fr lo

theorem run : witnesses (accPtr p xs 6) (UInt64.ofNat xs.length) t = result xs t := by
  have width : UInt64.ofNat xs.length - 7 = UInt64.ofNat (xs.length-7) := by
    have w := congrArg UInt64.ofNat (Nat.sub_add_cancel lo)
    rw [UInt64.ofNat_add,show UInt64.ofNat 7 = 7 by rfl] at w
    rw [← w,UInt64.add_sub_cancel]
  have fit : UInt64.ofNat xs.length ≤ 71 ↔ xs.length ≤ 71 := by
    rw [UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64];rfl
  have bound : 6+(xs.length-7) < xs.length := by omega
  have start := CancelWitnessScan.run h fr bound
  rw [witnesses,width,result]
  unfold Clean Fresh flag
  by_cases clean : Free xs 6 (xs.length-7)
  · rw [ite_eq_left clean] at start ⊢
    rw [bind start]
    by_cases cap : xs.length ≤ 71
    · have pass : SolanaM.require (decide (UInt64.ofNat xs.length ≤ 71)) 6011 t = .ok () t :=
        (require_ok_iff ..).mpr ⟨decide_eq_true (fit.mpr cap),rfl⟩
      rw [ite_eq_left cap,bind pass,BankReleaseUnique.outcome h fr bound]
      split <;> rfl
    · rw [ite_eq_right cap,decide_eq_false (fun a => cap (fit.mp a))]
      rfl
  · rw [ite_eq_right clean] at start ⊢
    rw [refused start]

theorem accepted {extra : Ptr} {u : SvmState} :
    witnesses (accPtr p xs 6) (UInt64.ofNat xs.length) t = .ok extra u ↔
      Clean xs ∧ xs.length ≤ 71 ∧ Fresh xs ∧ flag xs = extra ∧ t = u := by
  rw [run h fr lo,result]
  split
  · next clean =>
    split
    · next cap => by_cases fresh : Fresh xs <;> simp [fresh,cap,clean]
    · next cap => simp [cap]
  · next bad => simp [bad]

end Program.CancelWitnessTail
