import BankReleaseUnique

namespace Program.BankReleaseTail
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankWire
open SetupDispatch (advance)
variable {a : ReleaseRoute.Slots} {count n extra : Ptr} {m : Nat}

open BankWithdrawalCursor
open scoped Classical
variable {seen : Ptr} {q : UInt8}

def Clean (xs : List SerializedAccSpec) := BankReleaseMarkers.Free xs 6 (xs.length-7)
def Fresh (xs : List SerializedAccSpec) := BankReleaseFresh.Fresh xs 6 (xs.length-7) 0
def Full (xs : List SerializedAccSpec) := BankWitnessFlag.Full xs 6 (xs.length-7)
noncomputable def flag (xs : List SerializedAccSpec) := BankWitnessFlag.extra xs 6 (xs.length-7) 0

theorem normal : flag xs = 0 ↔ Full xs := by
  simp [flag,BankWitnessFlag.extra,Full]

theorem outcome (h : BankObserved.Input s p xs len) (f : Frame s t used)
    (lo : 7 ≤ xs.length) :
    ReleaseSigned.witnesses (accPtr p xs 6) (UInt64.ofNat xs.length) t =
      if _ : Clean xs then
        if _ : xs.length ≤ 71 then
          if _ : Fresh xs then .ok (flag xs) t else .err 6008 t
        else .err 6011 t
      else .err 2040 t := by
  have exactLen : (UInt64.ofNat xs.length).toNat = xs.length := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.lenLt64]
  have width : UInt64.ofNat xs.length - 7 = UInt64.ofNat (xs.length-7) := by
    have w := congrArg UInt64.ofNat (Nat.sub_add_cancel lo)
    rw [UInt64.ofNat_add,show UInt64.ofNat 7 = 7 by rfl] at w
    rw [← w,UInt64.add_sub_cancel]
  have bound : 6+(xs.length-7) < xs.length := by omega
  have fit : UInt64.ofNat xs.length ≤ 71 ↔ xs.length ≤ 71 := by
    rw [UInt64.le_iff_toNat_le,exactLen];rfl
  rw [ReleaseSigned.witnesses,width]
  have start := BankReleaseMarkers.tail h f bound
  have finish := BankReleaseUnique.outcome (seen := 0) h f bound
  unfold Clean Fresh flag
  by_cases clean : BankReleaseMarkers.Free xs 6 (xs.length-7)
  · rw [dite_eq_left clean] at start ⊢
    rw [SetupDispatch.advance _ start]
    by_cases cap : xs.length ≤ 71
    · rw [dite_eq_left cap]
      have pass : SolanaM.require (UInt64.ofNat xs.length <= 71) 6011 t = .ok () t := by
        simp [SolanaM.require,fit,cap];rfl
      rw [SetupDispatch.advance _ pass,finish]
    · rw [dite_eq_right cap]
      simp [Bind.bind,SolanaM.bind,SolanaM.require,fit,cap]
      rfl
  · rw [dite_eq_right clean] at start ⊢
    simp only [Bind.bind,SolanaM.bind,start]

end Program.BankReleaseTail
