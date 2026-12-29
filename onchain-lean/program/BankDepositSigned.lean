import BankDepositFailure

namespace Program.BankDepositSigned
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
open BankDepositStop BankDepositFailure

variable (h : Contract s p xs len r keys false)
include h

theorem committed (ok : CashSigned.entry p s = .ok () post) :
    Request s p xs len r keys false ∧ Output s post p xs len r false :=
  BankCashDecision.committed h (nine h.wire h.selector ok) (by simp [CashWitness.Direct]) ok

theorem decision : GovernProof.Success (CashSigned.entry p s) ↔ Request s p xs len r keys false := by
  constructor
  · rintro ⟨post,ok⟩
    exact (committed h ok).1
  · exact BankCashDecision.accepts h

theorem refused : (¬ Request s p xs len r keys false) ↔
    ∃ code post, CashSigned.entry p s = .err code post ∧ Failure s p xs len code post ∧
      OwnerReceipt.visible s (CashSigned.entry p s) = s := by
  rw [← decision h]
  constructor
  · intro no
    obtain ⟨code,post,err,rollback⟩ := BankShape.rollback (s := s) no
    exact ⟨code,post,err,failed h err,rollback⟩
  · rintro ⟨_,_,err,_⟩ ⟨_,ok⟩
    rw [err] at ok
    contradiction

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (r : Runtime) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post => Request s p xs len r keys false ∧ Output s post p xs len r false
  | .err code post => ¬ Request s p xs len r keys false ∧ Failure s p xs len code post ∧
      OwnerReceipt.visible s (.err code post) = s

theorem complete : Receipt s p xs len r keys (CashSigned.entry p s) := by
  cases op : CashSigned.entry p s with
  | ok a t => cases a;exact committed h op
  | err c t => exact ⟨(refused h).mpr ⟨c,t,op,by rw [op];exact ⟨failed h op,rfl⟩⟩,failed h op,rfl⟩

theorem settled (i : Engine.Inputs) (runtime : i.env.runtime = r)
    (host : i.host = CashHost.host s.slot) (ok : CashSigned.entry p s = .ok () post) :
    ∃ b, Terms r (dataRows s p xs) (units s p xs len) false b ∧
      Engine.dispatch i (BankWire.message s p xs len) (records s p xs) =
        ⟨true,records post p xs,[CashHost.log (dataRows s p xs) (units s p xs len) s.slot false b],
          some (CashEntry.request (context (dataRows s p xs)) (units s p xs len) false)⟩ := by
  subst r
  obtain ⟨req,out⟩ := committed h ok
  exact BankCashHost.settled i h.selector host req out

end Program.BankDepositSigned
