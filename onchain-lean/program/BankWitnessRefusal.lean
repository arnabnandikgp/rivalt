import BankWithdrawalOccupied
import BankWitnessKeys

namespace Program.BankWitnessRefusal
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

open BankCashAliases BankCashRemaining

variable (h : Profile s p xs len r keys true) (first : First xs keys)
    (busy : ¬ Clear (dataRows s p xs).m)

include h first busy

theorem necessary (ok : CashSigned.entry p s = .ok () post) :
    NoWriter keys xs.length ∧ BankWitnessKeys.Distinct keys xs.length := by
  obtain ⟨clean,_,distinct,_,t,_,⟨fit,_,pre⟩,_⟩ := BankWithdrawalLimit.occupied h busy ok
  have sh := checked h.wire (by have := h.room;omega) fit.1 pre
  exact ⟨(BankCashAliases.clean first h.canonical fit sh).mp clean,
    (BankWitnessKeys.keysMatch first h.canonical fit.2).mp distinct⟩

theorem refused (aliasing :
    ¬ (NoWriter keys xs.length ∧ BankWitnessKeys.Distinct keys xs.length)) :
    ∃ code post, CashSigned.entry p s = .err code post ∧ OwnerReceipt.visible s (CashSigned.entry p s) = s :=
  BankShape.rollback (fun ⟨_,ok⟩ => aliasing (necessary h first busy ok))

theorem early (pre : BankWithdrawalPrefix.Reached s p xs len t)
    (idle : BankWithdrawalStart.idle (dataRows s p xs).m)
    (limit : xs.length ≤ 73) (clean : NoWriter keys xs.length)
    (dup : ¬ BankWitnessKeys.Distinct keys xs.length) :
    CashSigned.entry p s = .err 6008 t ∧ traceOf t = traceOf s := by
  obtain ⟨fit,wide,step⟩ := pre
  have sh := checked h.wire (by have := h.room;omega) fit.1 step
  have frame := (admission h fit.1 sh).frame _ step
  have view := BankWithdrawalRoute.margin h fit.1 step
  have scan := BankCashRemaining.outcome h.wire frame fit.1 view rfl (w := true) (fun _ => idle)
  have bad : ¬ BankCashUniquePass.ValidTail (dataRows s p xs).m xs :=
    fun good => dup ((BankWitnessKeys.keysMatch first h.canonical fit.2).mp
      ((good.resolve_left busy).resolve_left (Nat.not_lt.mpr limit)))
  rw [dite_eq_left ((BankCashAliases.clean first h.canonical fit sh).mpr clean),
    dite_eq_right (fun ok => bad (ok rfl))] at scan
  rw [BankWithdrawalRoute.route h fit wide step,BankWithdrawalStart.run]
  simp only [Bind.bind,SolanaM.bind,scan]
  exact ⟨trivial,frame.trace⟩

end Program.BankWitnessRefusal
