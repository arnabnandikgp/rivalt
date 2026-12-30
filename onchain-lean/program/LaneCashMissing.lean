import LaneCashSite

namespace Program.LaneCashMissing
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (snapshot)
open Governance (Env)
open Portfolio (Row)
open CollectSelected (locate)
open CollectSequence (refused)
open CollectPath (Valid)
open LaneCashSite (Site)
open LaneCashProbe (reject absent)
variable {s t u : SvmState} {ctx ip : Ptr} {e : Env} {a : Accounts} {x : Row} {rows : List Raw}
    {older ks : List Key} {st : Raw} {keys : RiskWire.Keys}

def Rejected (s : SvmState) (ctx ip : Ptr) :=
  ∃ code t, Collect.snapshot ctx (ip+53) s = .err code t ∧ traceOf t = traceOf s

def Usable (e : Env) (a : Accounts) (rows : List Raw) (x : Row) (ks : List Key) :=
  snapshot e a rows = some (x,ks) ∧ CollectRow.Rates x

def Denied (s : SvmState) (ctx ip : Ptr) (e : Env) (a : Accounts) (rows : List Raw) :=
  (¬ ∃ x ks, Usable e a rows x ks) ∧ Rejected s ctx ip

theorem unavailable (h : Denied s ctx ip e a rows) {req : LaneCashWire.Request}
    (dir : req.into = false) : LaneCashPlan.plan e a rows req = none := by
  cases op : LaneCashPlan.plan e a rows req with
  | none => rfl
  | some p =>
    rcases LaneCashSelection.decision.mp op with ⟨into,_⟩|⟨_,x,ks,_,_,snap,ok,_⟩
    · simp [dir] at into
    have valid := (LaneCashMove.outgoing.mp ok).2.2.2.1
    exact False.elim (h.1 ⟨x,ks,snap,(CollectContribution.pieces valid).2.1⟩)

theorem early (h : Rejected s ctx ip) (m l b r n : Ptr) :
    LaneCashPayRun.Refusal s (LaneCash.withdraw ctx m ip l b r n) := by
  obtain ⟨code,t,fail,quiet⟩ := h
  have prep := LaneCashExit.refused fail l b n
  refine ⟨code,t,?_,quiet⟩
  rw [LaneCash.withdraw,refused prep]

theorem state (h : Site s ctx ip rows older e a keys)
    (miss : RiskWire.lookup rows keys.state = none) : Denied s ctx ip e a rows := by
  obtain ⟨t,err,fr⟩ := CollectSequence.stateMissing h.view h.answers
    (Nat.le_trans (by decide) h.room) miss
  refine ⟨?_,6027,t,absent err,fr.trace⟩
  rintro ⟨_,_,ok,_⟩
  obtain ⟨_,_,one,_⟩ := LaneCashOracle.ready h.derived ok
  rw [miss] at one
  contradiction

variable {acc : Ptr}
theorem invalid (h : Site s ctx ip rows older e a keys)
    (one : RiskWire.lookup rows keys.state = some st)
    (first : CollectState.First s u ctx (ip+53) acc e keys rows older st)
    (bad : ¬ Valid e st keys.market) : Denied s ctx ip e a rows := by
  obtain ⟨code,err⟩ := reject (s:=u) (LaneCashProbe.state acc (s.readU64 ctx) (CollectMarket.buffer s))
    (fun x op => by cases x;exact bad ((first.validate u).mp op).1)
  have miss : locate ctx (ip+53) s = .err code u := by
    rw [first.step,CollectPath.finish,refused err]
  refine ⟨?_,code,u,absent miss,first.effect.trace⟩
  rintro ⟨_,_,ok,_⟩
  obtain ⟨_,_,sel,_,valid⟩ := LaneCashOracle.ready h.derived ok
  rw [one] at sel
  cases sel
  exact bad valid

theorem riskAbsent (h : Site s ctx ip rows older e a keys)
    (first : CollectState.First s u ctx (ip+53) acc e keys rows older st)
    (valid : Valid e st keys.market) (miss : RiskWire.lookup rows keys.risk = none) :
    Denied s ctx ip e a rows := by
  obtain ⟨t,err,fr⟩ := CollectRiskFind.absent h.view h.room first valid miss
  refine ⟨?_,6027,t,absent err,fr.trace⟩
  rintro ⟨_,_,ok,_⟩
  obtain ⟨_,_,_,two,_⟩ := LaneCashOracle.ready h.derived ok
  rw [miss] at two
  contradiction

end Program.LaneCashMissing
