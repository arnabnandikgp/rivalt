import BankCashUniquePass

namespace Program.BankCashRemaining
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

def Clean (xs : List SerializedAccSpec) :=
  ∀ j, 9 ≤ j → j < xs.length → ¬ Blocked (marker xs j)

theorem original (orig : BankOriginal.Unique xs) : Clean xs := by
  intro j _ hi
  rw [marker,ite_eq_right (by simp [orig _ hi])]
  unfold Blocked
  decide

theorem scanned (h : BankObserved.Input s p xs len) (f : Frame s t used)
    (lo : 9 ≤ xs.length) :
    CashSigned.scan (accPtr p xs 8) (UInt64.ofNat xs.length-9) t =
      if _ : Clean xs then .ok (accPtr p xs (xs.length-1)) t else .err 2040 t := by
  have idx : 8 + (xs.length-9) < xs.length := by omega
  have eq : Free xs 8 (xs.length-9) = Clean xs := by
    apply propext
    exact ⟨fun a j ge lt => a _ ge (by omega),fun a j ge le => a _ ge (by omega)⟩
  have width : UInt64.ofNat xs.length - 9 = UInt64.ofNat (xs.length-9) := by
    have w := congrArg UInt64.ofNat (Nat.sub_add_cancel lo)
    rw [UInt64.ofNat_add,show UInt64.ofNat 9 = 9 by rfl] at w
    rw [← w,UInt64.add_sub_cancel]
  rw [width,tail h f idx,show 8+(xs.length-9) = xs.length-1 by omega]
  simp only [eq]

open BankCashUniquePass

theorem outcome (h : BankObserved.Input s p xs len) (f : Frame s t used)
    (lo : 9 ≤ xs.length) (im : OwnerProof.MarginImage t (AccountView.dataPtr x.m) a)
    (tok : x.tok = accPtr p xs 8) (free : w = true → BankWithdrawalStart.idle a) :
    CashSigned.remaining x.m x.tok (UInt64.ofNat xs.length) w t =
      if _ : Clean xs then
        if _ : w = true → ValidTail a xs then .ok (if w then flag a xs else 0) t else .err 6008 t
      else .err 2040 t := by
  by_cases nine : xs.length = 9
  · have clear : flag a xs = 0 := BankCashUniquePass.none a (by intro j ge hi;omega)
    rw [dite_eq_left (show Clean xs by intro j l u;omega)]
    rw [dite_eq_left (show w = true → ValidTail a xs from fun _ => .inr (.inr
      (by intro j ge hi;omega))),clear,ite_self,nine]
    rfl
  have ne : UInt64.ofNat xs.length ≠ 9 := by
    rw [Ne,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64]
    exact nine
  rw [CashSigned.remaining,ite_eq_left (bne_iff_ne.mpr ne),tok]
  cases w
  · simp only [Bool.false_eq_true,ite_false,Bind.bind,SolanaM.bind,scanned h f lo]
    by_cases ok : Clean xs <;> simp [ok] <;> rfl
  · have eq := im.session.trans (free rfl)
    simp only [ite_true,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU64,rawLoadU64,
      UInt64.mul_comm _ 96,eq,beq_self_eq_true,show SolanaM.require true 6042 t = .ok () t by rfl,
      scanned h f lo]
    have extra := pass h f lo im tok (free rfl)
    rw [tok] at extra
    by_cases ok : Clean xs
    · rw [dite_eq_left ok,dite_eq_left ok]
      by_cases valid : ValidTail a xs
      · rw [dite_eq_left valid] at extra
        simp only [extra,dite_eq_left (show True → ValidTail a xs from fun _ => valid)]
      · rw [dite_eq_right valid] at extra
        simp only [extra,dite_eq_right (show ¬ (True → ValidTail a xs) from fun test => valid (test trivial))]
    · rw [dite_eq_right ok,dite_eq_right ok]

theorem result (h : BankObserved.Input s p xs len) (f : Frame s t used)
    (lo : 9 ≤ xs.length) (im : OwnerProof.MarginImage t (AccountView.dataPtr x.m) a)
    (tok : x.tok = accPtr p xs 8) (free : w = true → BankWithdrawalStart.idle a)
    (orig : BankOriginal.Unique xs) :
    CashSigned.remaining x.m x.tok (UInt64.ofNat xs.length) w t =
      if _ : Clean xs then .ok 0 t else .err 2040 t := by
  have valid : ValidTail a xs := .inr (.inr (BankCashUniqueScan.original orig lo))
  have full : BankWitnessFlag.Full xs 8 (xs.length-9) := by
    intro j ge hi
    simp [marker,orig j (by omega)]
  rw [outcome h f lo im tok free,BankCashUniquePass.none a full,ite_self]
  simp only [dite_eq_left (show w = true → ValidTail a xs from fun _ => valid)]

end Program.BankCashRemaining
