import LaneCashOracle
import LaneEndReads

namespace Program.LaneCashProbe
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Portfolio (Row)
open CollectSelected (Found locate inspect)
open CollectSequence (refused)
open BankActiveProbe (ReadOnly)
variable {s t u : SvmState} {ctx ip : Ptr} {x : Row} {f : Found}

theorem header (acc pid size tag code : Ptr) : ReadOnly (Govern.record acc pid size tag code) := by
  unfold Govern.record requireNonDup AccountView.requireNonDup Owner.check
  repeat' first
    | exact LaneEndReads.sameKey _ _ _
    | exact BankActiveProbe.check _ _
    | (refine BankActiveProbe.bind ?_ ?_)
    | (intro s;rfl)
    | intro _

theorem state (acc pid buf : Ptr) : ReadOnly (CollectPath.state acc pid buf) :=
  BankActiveProbe.bind (header _ _ _ _ _) (fun _ => LaneEndReads.sameKey _ _ _)

theorem inspectRisk (ctx ip : Ptr) (f : Found) : ReadOnly (inspect ctx ip f) := by
  unfold inspect CollectWindow.check
  repeat' first
    | exact header _ _ _ _ _
    | exact LaneEndReads.sameKey _ _ _
    | exact BankActiveProbe.check _ _
    | (refine BankActiveProbe.bind ?_ ?_)
    | (intro s;rfl)
    | intro _

theorem rates (p : Ptr) : ReadOnly (CollectRates.check p) := by
  unfold CollectRates.check
  repeat' first
    | exact BankActiveProbe.check _ _
    | (refine BankActiveProbe.bind ?_ ?_)
    | (intro s;rfl)
    | intro _

theorem reject {α : Type} {op : SolanaM α}
    (h : ReadOnly op) (no : ∀ x, op s ≠ .ok x s) : ∃ code, op s = .err code s := by
  have ro := h s
  cases eq : op s with
  | ok x u =>
    rw [eq] at ro
    change u = s at ro
    exact False.elim (no x (eq.trans (by rw [ro])))
  | err code u =>
    rw [eq] at ro
    exact ⟨code,by rw [show u = s from ro]⟩

theorem absent {code : Ptr} (h : locate ctx ip s = .err code t) :
    Collect.snapshot ctx ip s = .err code t := by
  rw [CollectWalk.snapshot,CollectSelected.split,refused (refused h _)]

end Program.LaneCashProbe
