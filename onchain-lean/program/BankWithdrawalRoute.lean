import BankWithdrawalStart

namespace Program.BankWithdrawalRoute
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
open BankWithdrawalStart
variable (h : Profile s p xs len r keys true)

theorem sequence (x : Slots) (n count : Ptr) :
    (do
      let extra ← CashSigned.remaining x.m x.tok count true
      Cash.move x.o x.d x.m x.l x.mint x.auth x.v x.w x.tok x.pid n count true extra : SolanaM Unit) =
    BankWithdrawalStart.run x n count := by
  simp only [BankCashScan.move x]
  rfl

include h

theorem margin (cnt : 9 ≤ xs.length) (pre : inspect (layout p xs len) s = .ok () t) :
    OwnerProof.MarginImage t (AccountView.dataPtr (layout p xs len).m) (dataRows s p xs).m := by
  have sh := checked h.wire (by have := h.room;omega) cnt pre
  have check := admission h cnt sh
  have im := linked h cnt sh
  have valid := check.iff.mp ⟨_,pre⟩
  exact OwnerRead.margin (after im.m (check.frame t pre)).bytes im.ms valid.2.2.1.2.2.2.2.2.2.2.1

theorem route (fit : Fits xs) (wide : 16 ≤ len.toNat)
    (pre : inspect (layout p xs len) s = .ok () t) :
    CashSigned.entry p s = BankWithdrawalStart.run (layout p xs len) (units s p xs len)
      (UInt64.ofNat xs.length) t := by
  have sh := checked h.wire (by have := h.room;omega) fit.1 pre
  have adv {f : Unit → SolanaM Unit} :
      (inspect (layout p xs len) >>= f) s = f () t := by
    simp only [Bind.bind,SolanaM.bind,pre]
  have width : SolanaM.require (len >= 16) Err.invalidInstructionData t = .ok () t := by
    have eq : (16:Ptr) ≤ len := UInt64.le_iff_toNat_le.mpr wide
    simp [SolanaM.require,eq];rfl
  have read : loadU64 (layout p xs len).msg 8 t = .ok (units s p xs len) t :=
    congrArg (fun a => SvmStep.ok a t)
      (BankCashScan.amount h.wire wide ((admission h fit.1 sh).frame _ pre))
  rw [BankCashWire.route h.wire h.selector fit,body,adv,SetupDispatch.advance _ width,
    SetupDispatch.advance _ read,sequence]

theorem session (ok : CashSigned.entry p s = .ok () post) :
    idle (dataRows s p xs).m := by
  obtain ⟨fit,wide,t,pre⟩ := passed h.wire h.selector ok
  apply Classical.byContradiction
  intro busy
  rw [route h fit wide pre,active (margin h fit.1 pre) busy] at ok
  contradiction

theorem countClear (empty : Clear (dataRows s p xs).m) (ok : CashSigned.entry p s = .ok () post) :
    xs.length = 9 := by
  obtain ⟨fit,wide,t,pre⟩ := passed h.wire h.selector ok
  apply Classical.byContradiction
  intro more
  have ne : UInt64.ofNat xs.length ≠ 9 := by
    rw [Ne,← UInt64.toNat_inj,UInt64.toNat_ofNat',Nat.mod_eq_of_lt h.wire.wire.lenLt64]
    exact more
  rw [route h fit wide pre] at ok
  rcases BankWithdrawalStart.clear (margin h fit.1 pre) empty ne (units s p xs len) with bad|bad <;>
    rw [bad] at ok <;> contradiction

end Program.BankWithdrawalRoute
