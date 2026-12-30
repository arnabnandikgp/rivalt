import LaneStartRun

namespace Program.LaneStartReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartFront (Prepared Full)
open LaneStartServices (Services rent)
open LaneStartScope (Scope retained later together)
open LaneStartWire (identities)
variable (h : Services s p len xs env addr) (many : 14 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openPos p len xs s = .ok mb t) (b : openLane p len xs t = .ok rb u)
open LaneStartWire (Find)
open LaneStartFinish (Can Terms)
open LaneStartLate (Checks)
open LaneStartStore (Base model ip cap)
open LaneStartScope (Away)
open LaneStartEconomics (Valid)
open LaneStartSaved (Written)
open MakerDynamic (data)
open CreateBank (cost)
variable {find : Find} {n lots : Ptr}
open LaneStartDecision (requests requested Plan Allows fees Unique)
open LaneStartLedger (slots balances ledger images projected)
open LaneStartTarget (Runtime)
open LaneStartBooks (Bound)
variable (rt : Runtime s p len xs env addr find) (tag : Select s p len xs)
    (unique : Unique s p xs)

variable {err : Ptr}
def Failure (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len err : Ptr) :=
  ((xs.length < 14 ∨ ¬Select s p len xs) ∧ post = s) ∨
  (14 ≤ xs.length ∧ Select s p len xs ∧
    ((gate p len xs s = .err err post ∧ traceOf post = traceOf s) ∨
      (gate p len xs s = .ok () s ∧
        (openPos p len xs s = .err err post ∨
          ∃ t k, openPos p len xs s = .ok k t ∧ t.logs = s.logs ∧
            (openLane p len xs t = .err err post ∨
              ∃ u b, openLane p len xs t = .ok b u ∧ u.logs = s.logs ∧
                ((late p len xs u = .err err post ∧ traceOf post = traceOf u) ∨
                  ∃ v, late p len xs u = .ok () v ∧ complete p xs k b v = .err err post ∧
                    traceOf post = traceOf u))))))

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find) : SvmStep Unit → Prop
  | .ok _ post => LaneStartRun.Posted s post p len xs env addr find
  | .err err post => ¬Allows s p xs len env addr find ∧ Failure s post p xs len err ∧
      OwnerReceipt.visible s (.err err post) = s

include many rt tag

theorem failure (step : LaneStart.entry p s = .err err post) : Failure s post p xs len err := by
  have h := rt.services
  rw [LaneStartRoute.dispatch h.initial.tab.wire h.initial.tab.below many tag,LaneStartRoute.run] at step
  refine .inr ⟨many,tag,?_⟩
  cases gateStep : gate p len xs s with
  | err c x =>
    have same := LaneStartQuiet.headers p len xs s
    rw [gateStep] at same
    simp only [Bind.bind,SolanaM.bind,gateStep,SvmStep.err.injEq] at step
    obtain ⟨rfl,rfl⟩ := step
    exact .inl ⟨rfl,same⟩
  | ok val x =>
    cases val
    obtain ⟨ready,eq⟩ := (LaneStartFront.checked (addr := addr) h.initial many tag x).mp gateStep
    subst x
    rw [MakerClock.bind gateStep] at step
    refine .inr ⟨rfl,?_⟩
    cases a : openPos p len xs s with
    | err c x =>
      simp only [Bind.bind,SolanaM.bind,a,SvmStep.err.injEq] at step
      obtain ⟨rfl,rfl⟩ := step
      exact .inl rfl
    | ok k t =>
      rw [MakerClock.bind a] at step
      have logs := (h.first t k a).1.logs
      refine .inr ⟨t,k,rfl,logs,?_⟩
      cases b : openLane p len xs t with
      | err c x =>
        simp only [Bind.bind,SolanaM.bind,b,SvmStep.err.injEq] at step
        obtain ⟨rfl,rfl⟩ := step
        exact .inl rfl
      | ok j u =>
        rw [MakerClock.bind b] at step
        refine .inr ⟨u,j,rfl,(h.second t u k j a b).1.logs.trans logs,?_⟩
        cases check : late p len xs u with
        | err c x =>
          have same := LaneStartQuiet.silent h many ready a b (rt.authority _ _ _ _ ready a b)
          rw [check] at same
          simp only [Bind.bind,SolanaM.bind,check,SvmStep.err.injEq] at step
          obtain ⟨rfl,rfl⟩ := step
          exact .inl ⟨rfl,same⟩
        | ok val v =>
          cases val
          rw [MakerClock.bind check] at step
          have proof := LaneStartTarget.result many ready a b rt check
          rw [step,LaneStartFinish.Result] at proof
          exact .inr ⟨v,rfl,step,proof.2.trans (LaneStartTarget.lateResult many ready a b rt check).2.trace⟩

end Program.LaneStartReceipt
