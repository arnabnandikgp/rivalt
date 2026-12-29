import BankWithdrawalPrefix

namespace Program.BankWithdrawalFlat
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
open BankWithdrawalStart BankWithdrawalPrefix
variable (c : Contract s p xs len r keys true)
    (empty : Clear (dataRows s p xs).m)

def Failure (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr)
    (post : SvmState) :=
  Early s p xs len code post ∨ ∃ t, Reached s p xs len t ∧
    ((9 < xs.length ∧ (code = 2040 ∨ code = 6000) ∧ post = t) ∨
     (xs.length = 9 ∧ BankCashStop.Stop s t (layout p xs len) (dataRows s p xs)
        (units s p xs len) true code post))

include c empty

theorem failed (err : CashSigned.entry p s = .err code post) : Failure s p xs len code post := by
  rcases prefixResult c.toProfile with ⟨_,_,eq,f⟩|⟨t,a⟩
  · rw [err] at eq
    cases eq
    exact .inl f
  obtain ⟨fit,wide,pre⟩ := a
  refine .inr ⟨t,⟨fit,wide,pre⟩,?_⟩
  rw [BankWithdrawalRoute.route c.toProfile fit wide pre] at err
  have view := BankWithdrawalRoute.margin c.toProfile fit.1 pre
  by_cases nine : xs.length = 9
  · have one : CashSigned.remaining (layout p xs len).m (layout p xs len).tok 9 true t = .ok () t := rfl
    have two : portfolio (layout p xs len) (units s p xs len) 9 t = .ok () t := by
      rw [CashWitness.portfolioClear view empty];rfl
    rw [nine,show UInt64.ofNat 9 = 9 by rfl,BankWithdrawalStart.run,
        SetupDispatch.advance _ one,SetupDispatch.advance _ two] at err
    have sh := checked c.wire (by have := c.room;omega) fit.1 pre
    have check := admission c.toProfile fit.1 sh
    have yes := check.iff.mp ⟨_,pre⟩
    have auth := ((CashProjection.authorized r (ordinary c.toProfile fit.1 sh yes)).mp yes).2
    have im := linked c.toProfile fit.1 sh
    have space := (BankCashOrder.space c.toProfile fit.1 sh).2
    have frame := check.frame _ pre
    exact .inr ⟨nine,BankCashStop.failed im (BankCashOrder.order c.toProfile fit.1 sh) frame
      auth yes.2.2.2.2.2.2.1 (CashPayout.transferRule im space frame pre (c.bank sh)) err⟩
  · have ne : UInt64.ofNat xs.length ≠ 9 := by
      rw [Ne,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt c.wire.wire.lenLt64]
      exact nine
    have lo := fit.1
    refine .inl ⟨by omega,?_⟩
    rcases BankWithdrawalStart.clear view empty ne (units s p xs len) with bad|bad <;>
      rw [bad] at err <;> cases err <;> simp

theorem committed (ok : CashSigned.entry p s = .ok () post) :
    Request s p xs len r keys true ∧ Output s post p xs len r true :=
  BankCashDecision.committed c (BankWithdrawalRoute.countClear c.toProfile empty ok)
    (fun _ => empty) ok

theorem decision : GovernProof.Success (CashSigned.entry p s) ↔ Request s p xs len r keys true :=
  ⟨fun ⟨_,ok⟩ => (committed c empty ok).1,BankCashDecision.accepts c⟩

theorem refused : (¬ Request s p xs len r keys true) ↔
    ∃ code post, CashSigned.entry p s = .err code post ∧ Failure s p xs len code post ∧
      OwnerReceipt.visible s (CashSigned.entry p s) = s := by
  rw [← decision c empty]
  constructor
  · intro no
    obtain ⟨code,post,err,rollback⟩ := BankShape.rollback (s := s) no
    exact ⟨code,post,err,failed c empty err,rollback⟩
  · rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
    rw [err] at ok
    contradiction

end Program.BankWithdrawalFlat
