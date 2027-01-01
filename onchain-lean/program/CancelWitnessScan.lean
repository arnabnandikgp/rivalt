import CancelWitness
import BankReleaseKeys

namespace Program.CancelWitnessScan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame)
open BankWithdrawalCursor (marker)
open CollectSequence (bind)
open CancelWitness (scan)
open scoped Classical
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i m used : Nat}

def Writes (j : Nat) := j = 4 ∨ j = 5 ∨ j = 6
def Free (xs : List SerializedAccSpec) (i m : Nat) :=
  ∀ j, i < j → j ≤ i+m → ¬ Writes (marker xs j).toNat

theorem writer (x : UInt8) : (x != 4 && x != 5 && x != 6) = true ↔ ¬ Writes x.toNat := by
  simp only [Writes,Bool.and_eq_true,bne_iff_ne,Ne,← UInt8.toNat_inj,
    show (4 : UInt8).toNat = 4 by rfl,show (5 : UInt8).toNat = 5 by rfl,
    show (6 : UInt8).toNat = 6 by rfl,not_or,and_assoc]

theorem step : Free xs i (m+1) ↔ ¬ Writes (marker xs (i+1)).toNat ∧ Free xs (i+1) m := by
  constructor
  · exact fun h => ⟨h _ (by omega) (by omega),fun j lo hi => h j (by omega) (by omega)⟩
  · rintro ⟨head,tail⟩ j lo hi
    by_cases eq : j = i+1
    · rw [eq];exact head
    exact tail j (by omega) (by omega)

theorem run (h : BankObserved.Input s p xs len) (fr : Frame s t used)
    (bound : i+m < xs.length) :
    scan (accPtr p xs i) (UInt64.ofNat m) t =
      if Free xs i m then .ok () t else .err 2040 t := by
  induction m generalizing i with
  | zero =>
    rw [ite_eq_left (show Free xs i 0 by intro j lo hi;omega),scan]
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
    have get : rawLoadU8 (accPtr p xs (i+1)) t = .ok (marker xs (i+1)) t :=
      congrArg (fun a => SvmStep.ok a t) (BankWithdrawalCursor.read h fr (by omega))
    rw [scan,dite_eq_right nz,bind (BankWithdrawalCursor.next h fr (by omega)),bind get,less,step]
    cases flag : (marker xs (i+1) != 4 && marker xs (i+1) != 5 && marker xs (i+1) != 6) with
    | false =>
      have no : ¬ ¬ Writes (marker xs (i+1)).toNat :=
        fun a => Bool.false_ne_true (flag.symm.trans ((writer _).mpr a))
      rw [ite_eq_right (fun a => no a.1)]
      rfl
    | true =>
      have pass : SolanaM.require true 2040 t = .ok () t := rfl
      rw [bind pass,ih (i:=i+1) (by omega),and_iff_right ((writer _).mp flag)]

end Program.CancelWitnessScan
