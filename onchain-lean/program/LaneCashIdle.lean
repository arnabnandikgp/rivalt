import LaneCashRetained

namespace Program.LaneCashIdle
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan journal destination)
open Governance (Env)
open LaneCashPrior (orders origin)
open TickMemberTag (tag)
open LaneCashDestination (Built)
variable {s t : SvmState} {ctx ip : Ptr} {a : Accounts} {rows : List Raw} {req : Request} {e : Env}
    {plan : Plan} {w : Ptr} {change : Venue.Tick.Change} {dir : Bool}

def inactive (a : Accounts) := orders a = true ∨ (origin a).q = 0
def bytes (a : Accounts) := if orders a then 2 :: Creation.zeros 26 else Creation.zeros 27
def result (a : Accounts) (plan : Plan) (rows : List Raw) : Venue.Tick.Change :=
  ⟨journal plan rows,[],bytes a⟩

theorem flat (prior : LaneCashPrior.valid e a rows) (off : inactive a) (no : orders a = false) :
    (origin a).q = 0 ∧ byte a.execution 81 = 0 := by
  have zero := off.resolve_left (by simp [no])
  exact ⟨zero,LaneCashPrior.flat prior no zero⟩

theorem metadata {env : FirmRule.Env} (dir : LaneCashWire.directory env a)
    (prior : LaneCashPrior.valid e a rows) (ok : LaneCashPlan.plan e a rows req = some plan)
    (off : inactive a) :
    TickRule.Metadata a.layout a.execution (origin a) (destination plan) (orders a) := by
  simp only [LaneCashWire.directory,Bool.and_eq_true,beq_iff_eq] at dir
  refine ⟨(LaneCashEffects.invariant ok).2.2.1.symm,?_,?_,?_,
    (LaneCashPrior.funded prior).2.2.2,?_⟩
  · exact dir.1.2
  · exact dir.1.1.2.trans dir.1.1.1.1.1.1.1.1.2.symm
  · exact dir.2.trans dir.1.1.1.1.1.1.1.2.symm
  · cases h : orders a
    · rw [(flat prior off h).2];rfl
    · rw [(LaneCashPrior.pending prior h).1];rfl

theorem model {env : FirmRule.Env} (dir : LaneCashWire.directory env a)
    (prior : LaneCashPrior.valid e a rows) (ok : LaneCashPlan.plan e a rows req = some plan)
    (off : inactive a) :
    Venue.Tick.migrate e a.layout a.execution (journal plan rows)
      (origin a) (destination plan) (orders a) = some (result a plan rows) :=
  TickRule.inactive (metadata dir prior ok off) (fun h => (LaneCashPrior.pending prior h).2)
    (flat prior off) _ _

theorem hold (ok : LaneCashPlan.plan e a rows req = some plan)
    (off : inactive a) (im : Built s t ctx ip w a plan) :
    (tag plan.position (orders a) == 1) = false ∧ TickMemberFrame.Frame s t (ctx+328) 0 ∧
      BytesAt t (ctx+328) (bytes a) := by
  have info := im.2
  cases h : orders a
  · have z : plan.position.q = 0 := by
      change (destination plan).q = 0
      rw [(LaneCashEffects.invariant ok).2.2.1]
      exact off.resolve_left (by simp [h])
    simp only [h,Bool.false_eq_true,ite_false,z,ite_true] at info
    simp only [tag,bytes,h,Bool.false_eq_true,ite_false,z,ite_true]
    exact ⟨rfl,info⟩
  · simp only [h,ite_true] at info
    simp only [tag,bytes,h,ite_true]
    exact ⟨rfl,info⟩

end Program.LaneCashIdle
