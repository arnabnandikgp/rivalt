import BankWitnessFlag

namespace Program.BankCashUniqueScan
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}
variable {z : UInt8} {m : Nat}
open BankWithdrawalCursor
open BankCashMarkers
open scoped Classical
variable {seen : Ptr} {q : UInt8}
open BankCashUnique

theorem outcome (h : BankObserved.Input s p xs len) (f : Frame s t used)
    (bound : i+m < xs.length) :
    CashSigned.unique (accPtr p xs i) (UInt64.ofNat m) seen t =
      if _ : Fresh xs i m seen then .ok (BankWitnessFlag.extra xs i m seen) t else .err 6008 t := by
  induction m generalizing i seen with
  | zero =>
    rw [dite_eq_left (show Fresh xs i 0 seen by intro j lo hi;omega),CashSigned.unique,BankWitnessFlag.nil]
    rfl
  | succ m ih =>
    have cap := h.wire.lenLt64
    have nz : UInt64.ofNat (m+1) ≠ 0 := by
      intro eq
      have := congrArg UInt64.toNat eq
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),UInt64.toNat_zero] at this
      omega
    have less : UInt64.ofNat (m+1) - 1 = UInt64.ofNat m := by
      rw [UInt64.ofNat_add,show UInt64.ofNat 1 = 1 by rfl,UInt64.add_sub_cancel]
    have idx : i+1 < xs.length := by omega
    have get : rawLoadU8 (accPtr p xs (i+1)) t = .ok (marker xs (i+1)) t :=
      congrArg (fun a => SvmStep.ok a t) (BankWithdrawalCursor.read h f idx)
    rw [CashSigned.unique,dite_eq_right nz,SetupDispatch.advance _ (BankWithdrawalCursor.next h f (by omega)),
      SetupDispatch.advance _ get,less]
    by_cases orig : marker xs (i+1) = 255
    · rw [ite_eq_left (beq_iff_eq.mpr orig)]
      simp only [Bind.bind,SolanaM.bind,pure,SolanaM.pure,ih (i := i+1) (by omega),skip orig,BankWitnessFlag.skip orig]
    rw [ite_eq_right (by simp [orig])]
    have rule := BankCashUnique.record (xs := xs) (i := i) (m := m) (seen := seen) rfl orig
    by_cases lt : marker xs (i+1) < 9
    · by_cases clear : (seen &&& (1 <<< (marker xs (i+1)).toUInt64)) = 0
      · simp only [rule,BankWitnessFlag.marked lt (m := m) (seen := seen),lt,clear,true_and,SolanaM.require,decide_true,beq_self_eq_true,
          ite_true,Bind.bind,SolanaM.bind,pure,SolanaM.pure,ih (i := i+1) (by omega)]
      · rw [dite_eq_right (fun x => clear (rule.mp x).2.1)]
        simp [SolanaM.require,lt,clear,Bind.bind,SolanaM.bind,pure,SolanaM.pure]
        rfl
    · rw [dite_eq_right (fun x => lt (rule.mp x).1)]
      simp [SolanaM.require,lt,Bind.bind,SolanaM.bind]
      rfl

def Distinct (xs : List SerializedAccSpec) := Fresh xs 8 (xs.length-9) 0

theorem original (h : BankOriginal.Unique xs) (lo : 9 ≤ xs.length) : Distinct xs := by
  intro j ge hi ne
  exact (ne (by rw [marker,ite_eq_right (by simp [h j (by omega)])])).elim

end Program.BankCashUniqueScan
