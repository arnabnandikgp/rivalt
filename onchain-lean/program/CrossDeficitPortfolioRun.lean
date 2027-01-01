import CrossDeficitLoad

namespace Program.CrossDeficitPortfolioRun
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
open CrossDeficitRead (pos)
open CrossDeficitPortfolio (snapshot visit)
open CrossDeficitSnapshot (locate authenticate pass Found)
open CrossDeficitBalance (Balance)
open PlacementPreview (sound)
open BankTrace (Silent)
variable {s t u : SvmState} {ctx ma addr : Ptr} {i : Nat}

open CrossDeficitWalk (each)
open CrossDeficitReview (Fields Reviewed)

/-- The service obligations are restricted to the actually reached prefix. -/
def Inputs (rt : Runtime) (slot : Ptr) (b : Bundle) (rest : List Row)
    (ctx ma : Ptr) (done : SvmState → List Item → Prop) :
    Nat → List Item → SvmState → Nat → Prop
  | _,prior,t,0 => done t prior
  | i,prior,t,n+1 =>
      Fields t ctx ma rt slot b rest i prior ∧
      ∀ x u, load rt slot b rest i = some x → visit ctx ma (UInt64.ofNat i) t = .ok () u →
        Reviewed t u ctx ma b i prior x →
        Inputs rt slot b rest ctx ma done (i+1) (prior++[x]) u n

variable {done : SvmState → List Item → Prop} {n : Nat}

theorem run (h : Inputs rt slot b rest ctx ma done i xs s n) :
    let walk := each (visit ctx ma) i n s
    match (List.range' i n).mapM (load rt slot b rest) with
    | none => ∃ code t, walk = .err code t ∧ traceOf t = traceOf s
    | some ys => ∃ t, walk = .ok () t ∧ done t (xs++ys) ∧ traceOf t = traceOf s := by
  induction n generalizing i xs s with
  | zero =>
    rw [Inputs] at h
    simp only [List.range'_zero,List.mapM_nil,each]
    exact ⟨s,rfl,by rw [List.append_nil];exact h,rfl⟩
  | succ n ih =>
    rw [Inputs] at h
    have hit := CrossDeficitLoad.result h.1
    cases first : load rt slot b rest i with
    | none =>
      rw [first] at hit
      obtain ⟨code,u,fail,quiet⟩ := hit
      simp only [List.range'_succ,List.mapM_cons,first,each,refused fail]
      exact ⟨code,u,rfl,quiet⟩
    | some x =>
      rw [first] at hit
      obtain ⟨u,op,read⟩ := hit
      have later := ih (h.2 x u first op read)
      cases tail : (List.range' (i+1) n).mapM (load rt slot b rest) with
      | none =>
        rw [tail] at later
        obtain ⟨code,v,fail,quiet⟩ := later
        simp only [List.range'_succ,List.mapM_cons,first,tail,each,bind op]
        exact ⟨code,v,fail,quiet.trans read.quiet⟩
      | some ys =>
        rw [tail] at later
        obtain ⟨v,step,fin,quiet⟩ := later
        rw [List.append_assoc,List.singleton_append] at fin
        simp only [List.range'_succ,List.mapM_cons,first,tail,each,bind op]
        exact ⟨v,step,fin,quiet.trans read.quiet⟩

end Program.CrossDeficitPortfolioRun
