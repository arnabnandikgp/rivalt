import LaneCashLocalChecks

namespace Program.LaneCashRuntime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashHost (clearing)
open Governance (Env asBytes field)
open LaneEndWire (domainTag)
open Creation (seed)
variable {a : Accounts} {rt : LaneCashHost.Runtime} {layout : Ptr} {x dom : Raw} {e : FirmRule.Env}
    {rr risk : Raw} {seeds : List Bytes} {answer : Option Key}

/-- For these stored accounts the executable requests a single address with the
stored bump. The older record lemmas accept a pair of address and bump. -/
def lookup (rt : LaneCashHost.Runtime) (x : Raw) (ss : List Bytes) :=
  (rt.address (ss ++ [[byte x 9]])).map (fun k => (k,byte x 9))

def domainEnv (rt : LaneCashHost.Runtime) (x : Raw) : Env :=
  {rt.venue with derive := lookup rt x}

def riskEnv (rt : LaneCashHost.Runtime) (risk rr : Raw) : Env :=
  {rt.venue with derive := fun ss =>
    if ss.head? = some (seed "exec") then lookup rt rr ss else lookup rt risk ss}

def layoutSeeds (x : Raw) := [seed "risk_layout",field x 42 4]
def domainSeeds (x : Raw) := [seed "domain",field x 10 2]

theorem requested :
    lookup rt x seeds = some (x.account.key,byte x 9) ↔
      rt.address (seeds ++ [[byte x 9]]) = some x.account.key := by
  unfold lookup
  cases rt.address (seeds ++ [[byte x 9]]) <;> simp

theorem layoutEq :
    (riskEnv rt risk rr).derive (layoutSeeds risk) = lookup rt risk (layoutSeeds risk) := by
  simp only [riskEnv,layoutSeeds,List.head?_cons,Option.some.injEq,
    ite_eq_right (by decide : seed "risk_layout" ≠ seed "exec")]

theorem execEq :
    (riskEnv rt risk rr).derive (BankReleaseExec.seeds x) =
      lookup rt rr (BankReleaseExec.seeds x) := by
  simp only [riskEnv,BankReleaseExec.seeds,List.head?_cons,ite_true]

theorem derives {e : Env} (same : e.derive seeds = lookup rt x seeds)
    (service : answer = rt.address (seeds ++ [[byte x 9]])) :
    GovernCheck.Derives e x seeds answer := by
  rw [GovernCheck.Derives,same,requested,service]

def Domain (e : FirmRule.Env) (x : Raw) :=
  FirmWriteRule.record e x 82 domainTag = true ∧ byte x 8 = 7 ∧
    e.address [seed "domain",field x 10 2,[byte x 9]] = some x.account.key

theorem domain (passive : x.executable = false) :
    Governance.domain (domainEnv rt x) x = true ↔ Domain (clearing rt) x := by
  simp only [Governance.domain,Governance.record,RiskWire.schema,domainEnv,Domain,
    FirmWriteRule.record,clearing,passive,Bool.not_false,Bool.and_true,Bool.and_eq_true,
    beq_iff_eq,requested,and_assoc]
  rfl

def Risk (e : FirmRule.Env) (dom x risk rr : Raw) :=
  FirmWriteRule.record e risk 64 [251,42,132,124,43,216,240,214] = true ∧ byte risk 8 = 7 ∧
  e.address [seed "risk_layout",field risk 42 4,[byte risk 9]] = some risk.account.key ∧
  key risk 10 = dom.account.key ∧ field risk 42 4 = field x 53 4 ∧
  FirmWriteRule.record e rr 124 [133,201,182,206,224,111,45,168] = true ∧ byte rr 8 = 7 ∧
  e.address [seed "exec",asBytes x.account.key,[byte rr 9]] = some rr.account.key ∧
  rr.account.writable = true ∧ key rr 10 = x.account.key ∧ key rr 42 = dom.account.key ∧
  byte rr 74 = 0 ∧ field rr 75 4 = field x 53 4 ∧ read rr.data 79 2 < read risk.data 54 2

theorem riskRule (lay : risk.executable = false) (ex : rr.executable = false) :
    BankReleaseRisk.rule (riskEnv rt risk rr) dom x risk rr ↔
      Risk (clearing rt) dom x risk rr := by
  have layout : (riskEnv rt risk rr).derive [seed "risk_layout",field risk 42 4] =
      lookup rt risk [seed "risk_layout",field risk 42 4] := layoutEq
  have clearingId : (riskEnv rt risk rr).runtime.clearing = (clearing rt).clearing := rfl
  simp only [BankReleaseRisk.rule,Registry.layoutOK,BankReleaseExec.rule,BankReleaseLinks.Linked,
    Governance.record,RiskWire.schema,Risk,FirmWriteRule.record,lay,ex,
    Bool.not_false,Bool.and_true,Bool.and_eq_true,beq_iff_eq,layout,execEq,requested,clearingId,and_assoc]
  rfl

end Program.LaneCashRuntime
