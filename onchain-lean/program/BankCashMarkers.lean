import BankWithdrawalCursor

namespace Program.BankCashMarkers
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

def Blocked (b : UInt8) := b = 2 ∨ b = 3 ∨ b = 6 ∨ b = 7
def Free (xs : List SerializedAccSpec) (i m : Nat) :=
  ∀ j, i < j → j ≤ i+m → ¬ Blocked (marker xs j)

open scoped Classical

theorem tail (h : BankObserved.Input s p xs len) (f : Frame s t used)
    (bound : i+m < xs.length) :
    CashSigned.scan (accPtr p xs i) (UInt64.ofNat m) t =
      if _ : Free xs i m then .ok (accPtr p xs (i+m)) t else .err 2040 t := by
  induction m generalizing i with
  | zero =>
    rw [dite_eq_left (show Free xs i 0 by intro j lo hi;omega),CashSigned.scan]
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
    rw [CashSigned.scan,dite_eq_right nz,SetupDispatch.advance _ (BankWithdrawalCursor.next h f (by omega)),
      SetupDispatch.advance _ get,less]
    have splitAt : Free xs i (m+1) ↔ ¬ Blocked (marker xs (i+1)) ∧ Free xs (i+1) m := by
      constructor
      · exact fun a => ⟨a _ (by omega) (by omega),fun j lo hi => a j (by omega) (by omega)⟩
      · rintro ⟨a,b⟩ j lo hi
        by_cases eq : j = i+1
        · rw [eq];exact a
        · exact b j (by omega) (by omega)
    cases flag : ((marker xs (i+1) &&& 0xfa) != 2) with
    | false =>
      have yes : Blocked (marker xs (i+1)) := (BankCashScan.writable _).mp flag
      rw [dite_eq_right (fun e => (splitAt.mp e).1 yes)]
      rfl
    | true =>
      have good : ¬ Blocked (marker xs (i+1)) := by
        intro bad
        have := (BankCashScan.writable _).mpr bad
        rw [flag] at this
        contradiction
      have pass : SolanaM.require true 2040 t = .ok () t := rfl
      rw [SetupDispatch.advance _ pass,ih (i := i+1) (by omega)]
      have eq := propext (splitAt.trans (and_iff_right good))
      simp only [eq,show i+1+m = i+(m+1) by omega]

end Program.BankCashMarkers
