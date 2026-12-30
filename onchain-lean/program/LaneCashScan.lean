import LaneCashBankResult

namespace Program.LaneCashScan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open GovernInput (Frame)
open BankWithdrawalCursor (marker)
variable {s t : SvmState} {b : Ptr} {p len count : Ptr} {xs : List SerializedAccSpec}
    {i n used : Nat}

def markers (xs : List SerializedAccSpec) (i n : Nat) :=
  (List.range' (i+1) n).map (marker xs)

def safe (i : UInt8) := i != 3 && i != 4 && i != 5 && i != 8

theorem smaller (count : Ptr) (eq : count.toNat = n+1) : count ≠ 0 ∧ (count-1).toNat = n := by
  refine ⟨by intro zero;rw [zero,UInt64.toNat_zero] at eq;omega,?_⟩
  have one : (1:Ptr).toNat = 1 := rfl
  rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega)),one]
  omega

variable (im : BankObserved.Input s p xs len) (fr : Frame s t used)
include im fr

theorem tag (hi : i < xs.length) :
    rawLoadU8 (accPtr p xs i) t = .ok (marker xs i) t :=
  congrArg (fun b => SvmStep.ok b t) (BankWithdrawalCursor.read im fr hi)

theorem scan (hi : i+n < xs.length) (eq : count.toNat = n) :
    LaneCashGuard.scan (accPtr p xs i) count t =
      if (markers xs i n).all safe then .ok (accPtr p xs (i+n)) t else .err 2040 t := by
  induction n generalizing i count with
  | zero =>
    have zero : count = 0 := UInt64.toNat_inj.mp eq
    subst count
    rw [LaneCashGuard.scan,dite_eq_left rfl]
    rfl
  | succ n ih =>
    obtain ⟨ne,sub⟩ := smaller count eq
    have mh : markers xs i (n+1) = marker xs (i+1) :: markers xs (i+1) n := by
      rw [markers,List.range'_succ,List.map_cons];rfl
    rw [LaneCashGuard.scan,dite_eq_right ne,bind (BankWithdrawalCursor.next im fr (i:=i) (by omega)),
      bind (tag im fr (i:=i+1) (by omega)),mh,List.all_cons]
    cases yes : safe (marker xs (i+1)) with
    | false =>
      have stop : SolanaM.require (safe (marker xs (i+1))) 2040 t = .err 2040 t := by rw [yes];rfl
      unfold safe at stop
      rw [refused stop]
      rfl
    | true =>
      have ok : SolanaM.require (safe (marker xs (i+1))) 2040 t = .ok () t := by rw [yes];rfl
      unfold safe at ok
      rw [bind ok,ih (i:=i+1) (by omega) sub,show i+1+n = i+(n+1) by omega,Bool.true_and]

end Program.LaneCashScan
