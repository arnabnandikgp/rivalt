import CrossDeficitSeries

namespace Program.CrossDeficitAttest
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
open CrossDeficitWalk (each)
open CrossDeficitPlan (Track scan first finish fits result signal output rewrite)
open CrossDeficitDecision (trace approved)
open CrossDeficitHold (visit)
open CrossDeficitSeries (gates)
open CrossDeficitSteps (close)
open CrossDeficitWritten (Written Buffers)
open OwnerTriple (logged)
variable {s t u : SvmState} {p ctx ma acct prev : Ptr} {a : Track} {ds : List SerializedAccSpec}

/-- The attempted trace is observed even if the bank exposes no writes. -/
def Matches (s : SvmState) (p : Ptr) (ds : List SerializedAccSpec) (ma acct : Ptr)
    (rt : Runtime) (slot : Ptr) (ix : Bytes) (b : Bundle) (rest : List Row)
    (outcome : Option (List Row) × List Bytes) (op : SvmStep Unit) :=
  match op with
  | .err _ v => outcome.1 = none ∧ traceOf v = traceOf (logged s outcome.2)
  | .ok _ v => ∃ xs a, approved rt slot ix b rest xs a ∧
      outcome = (some (rows (output b a) (rest.map (rewrite a))),trace b xs a) ∧
      Written s v p ds ma acct b rest xs a

def last (s : SvmState) (p : Ptr) (ds : List SerializedAccSpec) (ctx ma acct prev : Ptr)
    (b : Bundle) (rest : List Row) (xs : List Item) (t : SvmState) (a : Track) :=
  CrossDeficitClose.Inputs t ctx ma acct prev b rest xs a ∧
  (finish b rest xs a → fits b a → Buffers s t p ds ctx acct b rest a)

abbrev Inputs (s t : SvmState) (p : Ptr) (ds : List SerializedAccSpec) (ctx ma acct prev : Ptr)
    (rt : Runtime) (slot : Ptr) (b : Bundle) (rest : List Row) (xs : List Item) :=
  CrossDeficitSeries.Inputs rt slot b rest ctx ma acct (last s p ds ctx ma acct prev b rest xs)
    0 (first b) t xs

def complete (ctx ma acct prev : Ptr) (k : Nat) : SolanaM Unit := do
  each (visit ctx ma acct) 0 k
  close ctx ma acct prev

def outcome (b : Bundle) (rest : List Row) (xs : List Item) :=
  let (a,ok) := scan (first b) xs
  result b rest xs a ok

theorem final (read : CrossDeficitDecision.checked rt slot ix b rest xs)
    (done : last s p ds ctx ma acct prev b rest xs t a)
    (prior : traceOf t = traceOf (logged s (gates b a))) (ok : scan (first b) xs = (a,true)) :
    Matches s p ds ma acct rt slot ix b rest (result b rest xs a true) (close ctx ma acct prev t) := by
  by_cases yes : finish b rest xs a
  · obtain ⟨v,published,op⟩ := CrossDeficitFinalize.late done.1 yes
    rw [op,result,ite_eq_left (And.intro rfl yes)]
    by_cases room : fits b a
    · rw [ite_eq_left room,ite_eq_left room]
      exact ⟨xs,a,⟨read,ok,yes,room⟩,rfl,
        CrossDeficitWritten.written ⟨done.2 yes room,prior⟩ done.1 room published⟩
    · rw [ite_eq_right room,ite_eq_right room]
      exact ⟨rfl,CrossDeficitReport.trans prior published.event⟩
  · obtain ⟨code,op⟩ := CrossDeficitFinalize.early done.1 yes
    rw [op,result,ite_eq_right (fun h => yes h.2)]
    exact ⟨rfl,prior⟩

theorem checked (read : CrossDeficitDecision.checked rt slot ix b rest xs)
    (feed : Inputs s t p ds ctx ma acct prev rt slot b rest xs) (quiet : traceOf t = traceOf s) :
    Matches s p ds ma acct rt slot ix b rest (outcome b rest xs) (complete ctx ma acct prev xs.length t) := by
  have start : traceOf t = traceOf (logged s (gates b (first b))) := by
    rw [show gates b (first b) = [] by rfl,OwnerTriple.noneLogged,quiet]
  have run := CrossDeficitSeries.run feed start
  cases eq : scan (first b) xs with
  | mk a ok =>
    cases ok
    · simp only [eq,Bool.false_eq_true,ite_false] at run
      obtain ⟨code,v,op,earlier⟩ := run
      rw [complete,refused op,outcome,eq]
      simp only [result,Bool.false_eq_true,false_and,ite_false]
      exact ⟨rfl,earlier⟩
    · simp only [eq,ite_true] at run
      obtain ⟨v,op,done,prior⟩ := run
      rw [complete,bind op,outcome,eq]
      exact final read done prior eq

end Program.CrossDeficitAttest
