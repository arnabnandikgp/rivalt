import LaneCashSerialOutput
import LaneCashConservation

namespace Program.LaneCashBankResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashPlan (Plan)
open LaneCashHost (attempt execute logs)
open OwnerTriple (logged)
open LaneCashReceipt (Allowed)
open LaneCashAccounted (Result)
open BankWithdrawalTable (tailRows)
open BankWithdrawalLayout (zone)
open BankTable (records)
open BankWire (message)
open LaneCashSerial (fixedRows Input table Started)
open LaneCashSerialInput (data)
open LaneCashWriteSet (writes)
open BankRetain (Preserved)
open OwnerReceipt (visible)
variable {s u z : SvmState} {ctx : Ptr} {msg : Bytes} {plan : Plan} {out : Venue.Tick.Change}
    {rt : LaneCashHost.Runtime} {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
    {used : Nat} {h : Input s p len xs keys} {c : Venue.Tick.Cell} {step : SvmStep Unit}
    {accounts : List Raw}

def Matches (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) (accounts : List Raw) (step : SvmStep Unit) :=
  let host := execute rt (message s p xs len) accounts
  match step with
  | .ok _ post =>
    BankOriginal.Unique xs ∧ 9 ≤ xs.length ∧ accounts = records s p xs ∧
    (∃ plan out, Allowed rt (fixedRows s p xs) (tailRows s p xs) (message s p xs len) plan out) ∧
    host.committed = true ∧ Preserved s post p xs len writes ∧ records post p xs = host.rows ∧
    traceOf post = traceOf (logged s host.events)
  | .err code post => host.committed = false ∧ host.rows = accounts ∧
    visible s (.err code post) = s ∧ logs host = [] ∧
    traceOf post = traceOf (logged s host.events)

theorem host (rt : LaneCashHost.Runtime) (lo : 9 ≤ xs.length) :
    execute rt msg (records s p xs) =
      attempt rt (fixedRows s p xs) (tailRows s p xs) msg := by
  rw [LaneCashSerial.full lo]
  rfl

theorem decision (matchStep : Matches s p len xs rt accounts step) :
    (execute rt (message s p xs len) accounts).committed = true ↔ ∃ u, step = .ok () u := by
  cases step with
  | err c u =>
    rw [matchStep.1]
    simp
  | ok val u =>
    cases val
    exact iff_of_true matchStep.2.2.2.2.1 ⟨u,rfl⟩

theorem body {op : SolanaM Unit}
    (init : Started s z p len ctx xs keys rt.venue used h)
    (result : Result (zone (table h) keys) z ctx (accPtr p xs 3) (accPtr p xs 5)
      (accPtr p xs 4) (data p xs 8) (fixedRows s p xs) (tailRows s p xs) rt (message s p xs len) op) :
    Matches s p len xs rt (records s p xs) (op z) := by
  have lo := h.enough
  rcases result with ⟨plan,out,u,ok,run,done,trace⟩|⟨events,undo,code,u,err,trace⟩
  · obtain ⟨keep,bank⟩ := LaneCashSerialOutput.readback init ok done
    rw [run,Matches,host rt lo]
    refine ⟨h.witness.original,lo,rfl,⟨plan,out,ok⟩,(LaneCashConservation.events ok).2.1,keep,?_,
      trace.trans (LaneCashAfter.trace _ init.frame.trace)⟩
    rw [LaneCashReceipt.accepted ok]
    exact bank
  · rw [err,Matches,host rt lo,undo]
    exact ⟨rfl,(LaneCashSerial.full lo).symm,rfl,rfl,trace.trans (LaneCashAfter.trace _ init.frame.trace)⟩

end Program.LaneCashBankResult
