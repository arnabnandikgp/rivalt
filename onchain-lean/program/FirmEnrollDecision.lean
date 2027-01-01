import FirmEnrollPlan

namespace Program.FirmEnrollDecision
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {s t u v w post args : SvmState} {p g o q a b c y pid ix len count : Ptr}
  {gov owner cfg reg cap book sys out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key} {bump : UInt8}
open FirmEnrollRoute
variable {env : Governance.Env}
open FirmEnrollPay FirmEnrollOpen
variable {addr : List Bytes → Option Key}
open FirmEnrollBank
variable (h : Context s p xs len env addr keys) (many : 7 ≤ xs.length)
  (tag : Select s p len xs)
open FirmEnrollFront
open FirmEnrollRequest
open BankSetupMap (Call Outside)
variable {i : Nat}
open FirmEnrollScope FirmEnrollStart
variable (opened : allocating s t p xs len bump)
    (initial : Blank s t u p xs len (rt s env addr).env bump)
    (pre : Front s p xs (rt s env addr).env)
open FirmEnrollAccess
open FirmEnrollInput
open FirmEnrollLedger FirmEnrollPlan

include h many tag

theorem afterOpen (ok : gate p len xs s = .ok () s) (hit : openBook p len xs s = .ok bump t) :
    Receipt s p xs len env addr (FirmEnrollRoute.run p len xs s) := by
  obtain ⟨front,created,_⟩ := FirmEnrollPlan.paid h many tag ok hit
  obtain ⟨u,info⟩ := prepared h many tag created
  rw [FirmEnrollRoute.run,MakerClock.bind ok,MakerClock.bind hit,MakerClock.bind info.saved]
  cases test : verify p len xs u with
  | ok x v =>
    cases x
    have pass := finish h many tag created info front ok hit test
    simpa only [Bind.bind,SolanaM.bind,test] using pass
  | err code post =>
    have no : ¬Allows s p xs len env addr := by
      rintro ⟨_,_,plan,_⟩
      obtain ⟨_,yes⟩ := (spec h many tag created info front).iff.mpr ⟨plan.1,plan.2.2.2.2⟩
      cases (test.symm.trans yes)
    have tr := quiet p len xs u
    rw [test] at tr
    have savedLogs := (h.call many tag t bump created).1.logs
    have logs : traceOf post = traceOf t := Eq.trans tr info.chunk.write.quiet
    simp only [Bind.bind,SolanaM.bind,test,Receipt]
    exact ⟨no,.inr ⟨many,tag,.inr ⟨ok,.inr ⟨t,bump,u,hit,info.saved,.inl test,
      (congrArg (fun r => r.2.2.1) logs).trans savedLogs,savedLogs⟩⟩⟩,rfl⟩

theorem selected : Receipt s p xs len env addr (FirmEnrollRoute.run p len xs s) := by
  cases ok : gate p len xs s with
  | err code post =>
    have no : ¬Allows s p xs len env addr := by
      rintro ⟨_,_,plan,_⟩
      have hit := (execute h many tag).mpr ⟨plan.2.2.1,plan.2.2.2.1⟩
      cases (ok.symm.trans hit.1)
    simp only [FirmEnrollRoute.run,Bind.bind,SolanaM.bind,ok,Receipt]
    exact ⟨no,.inr ⟨many,tag,.inl ok⟩,rfl⟩
  | ok x t =>
    cases x
    have same := ((check h many _).mp ok).2
    subst t
    cases hit : openBook p len xs s with
    | err code post =>
      have no : ¬Allows s p xs len env addr := by
        rintro ⟨_,_,plan,_⟩
        obtain ⟨_,w,yes⟩ := (execute h many tag).mpr ⟨plan.2.2.1,plan.2.2.2.1⟩
        cases (hit.symm.trans yes)
      simp only [FirmEnrollRoute.run,Bind.bind,SolanaM.bind,ok,hit,Receipt]
      exact ⟨no,.inr ⟨many,tag,.inr ⟨ok,.inl hit⟩⟩,rfl⟩
    | ok k t => exact afterOpen h many tag ok hit

omit many tag in
theorem complete : Receipt s p xs len env addr (FirmEnroll.entry p s) := by
  by_cases n : 7 ≤ xs.length
  · by_cases sel : Select s p len xs
    · rw [dispatch h.input.wire h.input.low n sel]
      exact selected h n sel
    obtain ⟨_,err⟩ := wrong h.input.wire h.input.low n sel
    rw [err,Receipt]
    exact ⟨by rintro ⟨_,_,plan,_⟩;exact sel plan.2.1,.inl ⟨.inr sel,rfl⟩,rfl⟩
  rw [small h.input.wire (by omega),Receipt]
  exact ⟨by rintro ⟨_,_,plan,_⟩;exact n (Nat.le_of_eq plan.1.symm),.inl ⟨.inl (by omega),rfl⟩,rfl⟩

end Program.FirmEnrollDecision
