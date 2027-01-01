import CrossDeficitPortfolioRun
import CrossDeficitOpening
import CrossDeficitAttest

namespace Program.CrossDeficitExecute
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CollectSequence (bind refused)
open CrossDeficitWire (Slots)
open CrossDeficitSteps (start eligible setup body)
open CrossDeficitEligible (Decision)
open BankTrace (Silent)
variable {s t u v : SvmState} {ctx ma acct cash n : Ptr} {q : Slots}

open CrossDeficitAttest (Matches outcome)
open CrossDeficitPlan (attempt)
open CrossDeficitDecision (inspected checked)
open CrossDeficitPortfolio (visit)
open CrossDeficitWalk (each)
variable {p len : Ptr} {ds : List SerializedAccSpec}

abbrev holds (t : SvmState) (acct : Ptr) := (t.readU32 (dataPtr acct+99)).toUInt64

def last (s : SvmState) (p : Ptr) (ds : List SerializedAccSpec) (ctx ma acct cash : Ptr)
    (rt : Runtime) (slot : Ptr) (b : Bundle) (rest : List Row) (t : SvmState) (xs : List Item) :=
  Decision t ctx ma acct cash b xs ∧
  ∀ u, admissible b xs → setup ctx (holds t acct) t = .ok () u →
    CrossDeficitAttest.Inputs s u p ds ctx ma acct (holds t acct) rt slot b rest xs

def Inputs (s t : SvmState) (p : Ptr) (ds : List SerializedAccSpec) (ctx n : Ptr)
    (q : Slots) (rt : Runtime) (slot : Ptr) (b : Bundle) (rest : List Row) :=
  ∀ cash u, start q ctx n (dataPtr q.margin) t = .ok cash u →
    CrossDeficitPortfolioRun.Inputs rt slot b rest ctx (dataPtr q.margin)
      (last s p ds ctx (dataPtr q.margin) q.session cash rt slot b rest) 0 [] u (count b)

theorem silent {code : UInt64} (fail : ¬∃ xs, checked rt slot ix b rest xs)
    (eq : traceOf u = traceOf s) :
    Matches s p ds ma acct rt slot ix b rest (attempt rt slot ix (rows b rest)) (.err code u) := by
  have none : inspect rt slot ix b rest = none := by
    cases op : inspect rt slot ix b rest with
    | none => rfl
    | some xs => exact (fail ⟨xs,inspected.mp op⟩).elim
  simp only [attempt,rows,none]
  exact ⟨rfl,by rw [OwnerTriple.noneLogged];exact eq⟩

theorem expected (ok : checked rt slot ix b rest xs) :
    attempt rt slot ix (rows b rest) = outcome b rest xs := by
  simp only [attempt,rows,inspected.mpr ok,outcome]

theorem matched (pre : ready rt b ix rest) (clock : ObserveTime.Place (MakerClock.ptr t))
    (quiet : traceOf t = traceOf s) (h : Inputs s t p ds ctx n q rt slot b rest) :
    Matches s p ds (dataPtr q.margin) q.session rt slot ix b rest (attempt rt slot ix (rows b rest))
      (body q ctx n (count b) t) := by
  obtain ⟨cash,u,init,startQuiet⟩ := CrossDeficitOpening.stamped clock q ctx n (dataPtr q.margin)
  have first := CrossDeficitPortfolioRun.run (h cash u init)
  rw [← List.range_eq_range'] at first
  rw [body,bind init]
  cases seen : (List.range (count b)).mapM (load rt slot b rest) with
  | none =>
    rw [seen] at first
    obtain ⟨code,v,fail,still⟩ := first
    rw [refused fail]
    apply silent _ (still.trans (startQuiet.trans quiet))
    rintro ⟨xs,ok⟩
    have some := ok.2.1
    rw [seen] at some
    cases some
  | some xs =>
    rw [seen] at first
    obtain ⟨v,walk,done,still⟩ := first
    have before := still.trans (startQuiet.trans quiet)
    rw [List.nil_append] at done
    rw [bind walk]
    by_cases yes : admissible b xs
    · have read : checked rt slot ix b rest xs := ⟨pre,seen,yes⟩
      have op : eligible ctx (dataPtr q.margin) q.session cash v = .ok (holds v q.session) v :=
        (CrossDeficitEligible.accepted done.1).mpr ⟨yes,rfl,rfl⟩
      obtain ⟨w,run,prepared⟩ := CrossDeficitOpening.prepare ctx (holds v q.session) v
      have later := CrossDeficitAttest.checked read (done.2 w yes run) (prepared.trans before)
      rw [(CrossDeficitEligibility.currentRows read).1] at later
      rw [bind op,bind run,expected read]
      exact later
    · obtain ⟨code,w,fail,same⟩ := CrossDeficitOpening.denied done.1 yes
      rw [refused fail]
      apply silent _ (same.trans before)
      rintro ⟨ys,ok⟩
      have eq := Option.some.inj (ok.2.1.symm.trans seen)
      exact yes (eq ▸ ok.2.2)

end Program.CrossDeficitExecute
