import BankWithdrawalSigned

namespace Program.BankWithdrawalDispatch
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

open BankWithdrawalTable BankWithdrawalServices BankWithdrawalTerms
variable {e : Governance.Env} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}

open BankWithdrawalLayout CollectPoolLocator
variable {st out : Cross.Stage} {bal endBal : Balances}

variable (c : BankWithdrawalDecision.Context s p xs len e keys dir map)

include c

theorem settled (i : Engine.Inputs) (env : i.env = e) (directory : i.directory = dir)
    (host : i.host = CashHost.host s.slot) (ok : CashSigned.entry p s = .ok () post) :
    ∃ events, events ≠ [] ∧ post.logs = (OwnerTriple.logged s events).logs ∧
      Engine.dispatch i (BankWire.message s p xs len) (records s p xs) =
        ⟨true,records post p xs,events,
          some (CashEntry.request (context (dataRows s p xs)) (units s p xs len) true)⟩ := by
  subst e dir
  rcases BankWithdrawalSigned.committed c ok with
    ⟨flat,output⟩|⟨_,_,bal,out,endBal,eligible,effect,_,stored,_⟩
  · have req := (BankWithdrawalFlat.committed (c.flat flat) flat ok).1
    obtain ⟨cnt,wide,_,_,direct,_⟩ := req
    obtain ⟨_,b,_,_,image,same,receipt⟩ := output
    refine ⟨[CashHost.log (dataRows s p xs) (units s p xs len) s.slot true b],
      by simp,image.logs,?_⟩
    rw [BankCashHost.dispatched i c.selector host cnt wide direct,receipt,same]
    rfl
  · refine ⟨out.logs ++ [CashHost.log (dataRows s p xs) (units s p xs len) s.slot true endBal],
      by simp,effect.1.logs,?_⟩
    rw [Engine.exclusive _ _ _ (BankCashHost.inventory true) c.selector.symm,
      BankWithdrawalTable.full eligible.1,stored]
    simp only [BankCashHost.op,Engine.run,host]
    have run := effect.2
    unfold WithdrawHost.report at run
    simp only [BankWithdrawalBook.book,args] at run
    rw [run]
    simp [WithdrawHost.success]

end Program.BankWithdrawalDispatch
