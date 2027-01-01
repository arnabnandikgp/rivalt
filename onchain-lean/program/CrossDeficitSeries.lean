import CrossDeficitApply

namespace Program.CrossDeficitSeries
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
open CrossDeficitPlan (Track fresh next gate)
open CrossDeficitRead (Images pos magnitude negative)
open CrossDeficitGateResult (Posted events)
open CrossDeficitEligibility (Current)
open CrossDeficitDiscount (flag update)
open CrossDeficitHold (prepare hold visit)
open CrossDeficitPortfolio (riskAccount)
open WideMemory (value)
open WideDivide (pack)
open CrossDeficitPrepare (net)
open AdlPermitNet (Frame)
open OwnerTriple (logged)
variable {s t u v : SvmState} {ctx ma session r len : Ptr} {a : Track} {ls : List Nat} {i : Nat}

open CrossDeficitWalk (each)
open CrossDeficitApply (Applied Fetch Views)
open CrossDeficitPlan (scan)

def gates (b : Bundle) (a : Track) := a.additions.map (gate b)

theorem eventStep (b : Bundle) (a : Track) (x : Item) :
    gates b (next a x) = gates b a ++ events b a x := by
  rw [gates,gates,next,events]
  by_cases add : fresh a x
  · rw [ite_eq_left add,ite_eq_left add];simp
  · rw [ite_eq_right add,ite_eq_right add,List.append_nil]

/-- Per-row staging assumptions apply to the next row only if the preceding
row produced the proved scratch, write and gate effects. A failed tail need
not meet any of the assumptions for later items. -/
def Inputs (rt : Runtime) (slot : Ptr) (b : Bundle) (rest : List Row)
    (ctx ma session : Ptr) (done : SvmState → Track → Prop) :
    Nat → Track → SvmState → List Item → Prop
  | _,a,t,[] => done t a
  | i,a,t,x::tail =>
      ∃ u r len ls, Fetch t u ctx ma i r b x ∧ Current rt slot b rest i x ∧
        Views u ctx ma session r len i b a ls x tail ∧
        ∀ w, CrossDeficitPlan.ready a x → visit ctx ma session (UInt64.ofNat i) t = .ok () w →
          Applied u w ctx session r len b a ls x tail →
          Inputs rt slot b rest ctx ma session done (i+1) (next a x) w tail

variable {done : SvmState → Track → Prop}

theorem run (h : Inputs rt slot b rest ctx ma session done i a t xs)
    (old : traceOf t = traceOf (logged s (gates b a))) :
    let out := scan a xs
    let walk := each (visit ctx ma session) i xs.length t
    if out.2 then
      ∃ w, walk = .ok () w ∧ done w out.1 ∧ traceOf w = traceOf (logged s (gates b out.1))
    else ∃ code w, walk = .err code w ∧ traceOf w = traceOf (logged s (gates b out.1)) := by
  induction xs generalizing i a t with
  | nil =>
    rw [Inputs] at h
    simp only [scan,List.length_nil,each,ite_true]
    exact ⟨t,rfl,h,old⟩
  | cons x tail ih =>
    rw [Inputs] at h
    obtain ⟨u,r,len,ls,fetch,valid,im,more⟩ := h
    have one := CrossDeficitApply.result fetch valid im
    by_cases good : CrossDeficitPlan.ready a x
    · rw [ite_eq_left good] at one
      obtain ⟨w,step,updated⟩ := one
      have quiet := fetch.quiet.trans old
      have events : traceOf w = traceOf (logged s (gates b (next a x))) := by
        rw [eventStep]
        exact CrossDeficitReport.trans quiet updated.event
      simp only [scan,ite_eq_left good,List.length_cons,each,bind step]
      exact ih (more w good step updated) events
    · rw [ite_eq_right good] at one
      obtain ⟨code,w,fail,same⟩ := one
      simp only [scan,ite_eq_right good,List.length_cons,each,refused fail,Bool.false_eq_true,ite_false]
      exact ⟨code,w,rfl,same.trans old⟩

end Program.CrossDeficitSeries
