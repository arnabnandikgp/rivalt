import LaneCashPlacement
import TickReceipt

namespace Program.LaneCashRetained
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashProvision (Original)
open LaneCashBank (outside)
open LaneCashWindow (Window)
open CollectPoolLocator (Layout)
open Governance (Env)
open LaneCashReady (Ready)
open LaneEndField (len)
variable {s t : SvmState} {ctx m ip r l keyPtr layout : Ptr} {a : Accounts} {rows : List Raw}
    {older : List Key} {req : Request} {D : Layout} {e : Env} {plan : Plan} {j : Ptr} {dir : Bool}
    {ledger pool : Raw}

theorem present (found : LaneCashPlan.load e a rows = some (ledger,pool)) :
    ledger ∈ rows ∧ pool ∈ rows := by
  simp [LaneCashPlan.load,guard,Option.bind_eq_some_iff,Prod.exists] at found
  obtain ⟨_,_,_,left,_,_,_,_,right,terms⟩ := found
  have m1 := (RiskWire.lookup_bound left).1
  have m2 := (RiskWire.lookup_bound right).1
  grind only

theorem away (ok : LaneCashPlan.plan e a rows req = some plan)
    (window : Window D rows) (low : j.toNat < D.base) : outside D plan j := by
  unfold outside
  by_cases zero : plan.credit = 0
  · rw [(LaneCashEffects.unpaid ok zero).1];trivial
  obtain ⟨_,l,p,y,found,paid,_⟩ := LaneCashEffects.required ok (Nat.pos_of_ne_zero zero)
  obtain ⟨left,right⟩ := present found
  have leftAt := (window l left).1
  have rightAt := (window p right).1
  rw [paid]
  exact ⟨Or.inl (by dsimp;omega),Or.inl (by dsimp;omega),Or.inl (by dsimp;omega)⟩

theorem preserved (orig : Original D s ctx m ip r keyPtr a)
    (ok : LaneCashPlan.plan e a rows req = some plan)
    (window : Window D rows) (step : Ready D s t ctx m ip a rows plan older dir)
    (j : Ptr) (high : ip.toNat+157 ≤ j.toNat) (low : j.toNat < D.base) :
    t.mem j = s.mem j := by
  obtain ⟨lo,start,mid,key,_,_⟩ := orig.bounds
  have below := orig.below
  exact step.keep j (by omega) (by omega) (by omega) (by omega) (by omega) (by omega)
    (by omega) (by omega) (away ok window low)

theorem record (orig : Original D s ctx m ip r keyPtr a)
    (ok : LaneCashPlan.plan e a rows req = some plan)
    (window : Window D rows) (step : Ready D s t ctx m ip a rows plan older dir) :
    BytesAt t r a.execution.data := by
  have after := orig.bounds.last
  have last := orig.bounds.endAt
  have sz := orig.shape.execution
  exact FundEvent.move orig.record (fun j _ _ => preserved orig ok window step j (by omega) (by omega))

theorem widthWord (orig : Original D s ctx m ip r keyPtr a)
    (ok : LaneCashPlan.plan e a rows req = some plan)
    (window : Window D rows) (step : Ready D s t ctx m ip a rows plan older dir)
    (layoutIm : BytesAt s layout a.layout.data) (len : a.layout.data.length = 64)
    (after : ip.toNat+157 ≤ layout.toNat) (before : layout.toNat+64 ≤ r.toNat) :
    (t.readU64 (layout+46)).toNat = LaneCashPrior.width a := by
  have last := orig.bounds.endAt
  have im : BytesAt t layout a.layout.data :=
    FundEvent.move layoutIm (fun j _ _ => preserved orig ok window step j (by omega) (by omega))
  exact read64 im 46 (by omega)

end Program.LaneCashRetained
