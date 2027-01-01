import CrossDeficitWords
import BankWithdrawalCursor

namespace Program.CrossDeficitRemaining
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open BankWithdrawalCursor (marker)
open GovernInput (Frame)
open CollectSequence (bind refused)
variable {s t u : SvmState} {p len n : Ptr} {ds : List SerializedAccSpec} {i k used : Nat}

/-- One domain alias may occur in the remaining list. A second one would
repeat a remaining account, even though its marker also points to slot zero. -/
def permitted (ds : List SerializedAccSpec) (i : Nat) (seen : Ptr) : Nat → Prop
  | 0 => True
  | k+1 =>
    ((marker ds i = 0 ∧ seen = 0) ∨ marker ds i = ABI.nonDupMarker) ∧
    permitted ds (i+1) (if marker ds i == 0 then 1 else seen) k

abbrev allowed (ds : List SerializedAccSpec) (i k : Nat) := permitted ds i 0 k

theorem all (original : BankOriginal.Unique ds) (hi : i+k ≤ ds.length) : allowed ds i k := by
  suffices h : ∀ seen, permitted ds i seen k from h 0
  induction k generalizing i with
  | zero => exact fun _ => trivial
  | succ k ih =>
    intro seen
    refine ⟨.inr ?_,ih (by omega) _⟩
    rw [marker,original i (by omega)]
    rfl

theorem walked (seen : Ptr) (im : BankObserved.Input s p ds len) (fr : Frame s t used)
    (hi : i+k ≤ ds.length) (eq : n.toNat = k) :
    CrossDeficitAccounts.checkRows (accPtr p ds i) n seen t = .ok () u ↔
      permitted ds i seen k ∧ u = t := by
  induction k generalizing i n seen with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp eq
    subst n
    rw [CrossDeficitAccounts.checkRows,dite_eq_left rfl,permitted,true_and]
    change SvmStep.ok () t = SvmStep.ok () u ↔ u = t
    simp [eq_comm]
  | succ k ih =>
    have nz : n ≠ 0 := fun z => by rw [z,UInt64.toNat_zero] at eq;omega
    have sub : (n-1).toNat = k := by rw [CrossDeficitWords.less n (by omega)];omega
    have tag : rawLoadU8 (accPtr p ds i) t = .ok (marker ds i) t :=
      congrArg (fun b => SvmStep.ok b t) (BankWithdrawalCursor.read im fr (by omega))
    rw [CrossDeficitAccounts.checkRows,dite_eq_right nz,bind tag,permitted]
    rw [bind_ok_iff,OwnerContext.one]
    simp only [require_ok_iff,and_assoc,exists_and_left,exists_eq_left]
    rw [bind_ok_iff,OwnerContext.one]
    simp only [require_ok_iff,and_assoc,exists_and_left,exists_eq_left]
    rw [CollectSequence.bind (BankWithdrawalCursor.next im fr (i:=i) (by omega)),ih _ (by omega) sub]
    simp only [Bool.and_eq_true,bne_iff_ne,Bool.or_eq_true,beq_iff_eq,and_assoc]
    constructor
    · exact fun ⟨_,_,h,r⟩ => ⟨h,r⟩
    · rintro ⟨h,r⟩
      refine ⟨?_,?_,h,r⟩ <;> rcases h with ⟨h,_⟩|h <;> rw [h] <;> decide

theorem scan (im : BankObserved.Input s p ds len) (fr : Frame s t used)
    (hi : i+k ≤ ds.length) (eq : n.toNat = k) :
    CrossDeficitAccounts.remaining (accPtr p ds i) n t = .ok () u ↔
      allowed ds i k ∧ u = t := walked 0 im fr hi eq

end Program.CrossDeficitRemaining
