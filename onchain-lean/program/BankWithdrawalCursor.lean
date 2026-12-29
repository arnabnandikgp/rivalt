import BankWithdrawalFlat

namespace Program.BankWithdrawalCursor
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

def marker (xs : List SerializedAccSpec) (i : Nat) : UInt8 :=
  if (descriptor xs i).isDup then (descriptor xs i).dupIdx else ABI.nonDupMarker

variable (h : BankObserved.Input s p xs len) (f : Frame s t used)
include h f

theorem read (idx : i < xs.length) :
    t.readU8 (accPtr p xs i) = marker xs i := by
  have valid := BankDescriptor.valid h idx
  have := h.low
  have := h.wire.aboveAccLo
  have := h.wire.accPtr_toNat (Nat.le_of_lt idx)
  rw [SvmState.readU8,f.keep _ (by omega),marker]
  unfold ValidAccSlot at valid
  split
  · rename_i yes
    rw [ite_eq_left yes] at valid
    exact valid.1
  · rename_i no
    rw [ite_eq_right no] at valid
    exact valid.1

theorem next (idx : i < xs.length) :
    AccountView.nextCursor (accPtr p xs i) t = .ok (accPtr p xs (i+1)) t := by
  have a := ((nextCursor_ok_iff ..).mp (h.wire.nextCursor_at idx)).2
  have mark := (read h f idx).trans (read h (initial s) idx).symm
  refine (nextCursor_ok_iff ..).mpr ⟨rfl,?_⟩
  rw [mark]
  by_cases test : s.readU8 (accPtr p xs i) = ABI.nonDupMarker
  · have orig := BankShape.original (BankDescriptor.valid h idx) test
    obtain ⟨_,lo,_,_,fit⟩ := BankLayout.slot h.wire (BankTable.member idx) orig
    have eq := BankFrame.word (s := s) (t := t) (q := accPtr p xs i) (i := 88)
      (fun k ge _ => f.keep _ (Nat.le_trans h.low (Nat.le_trans lo ge))) (by omega) 80 (by decide)
    change t.readU64 (accPtr p xs i+ABI.accDataLenOffset) = _ at eq
    rw [eq]
    exact a
  · simpa only [beq_iff_eq,test,ite_false] using a

theorem successor (idx : i+1 < xs.length) :
    (do
      let a ← AccountView.nextCursor (accPtr p xs i)
      rawLoadU8 a : SolanaM UInt8) t = .ok (marker xs (i+1)) t := by
  rw [SetupDispatch.advance _ (next h f (by omega))]
  exact congrArg (fun b => SvmStep.ok b t) (read h f idx)

end Program.BankWithdrawalCursor
