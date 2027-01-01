import CancelGateResult
import PlacementQuiet

namespace Program.CancelGateQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open BankTable (descriptor member Data)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {packed : Bool} {i n : Nat}

open BankObserved
open CancelGateInput (slots rows headers run)

open CancelGateResult (Ready)
open BankTrace (Silent)

theorem fixed (p len : Ptr) (xs : List SerializedAccSpec) :
    Silent (headers p len xs) := by
  unfold headers CancelGateBank.fixed CancelGate.fixed
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind (BankFundTrace.domain _ _)
  intro
  apply BankTrace.bind
  · unfold CancelGate.listing
    exact BankTrace.bind (BankFundTrace.market _ _) (fun _ => BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (PlacementQuiet.layoutRead _ _ _ _)
  intro
  apply BankTrace.bind (PlacementQuiet.financialRead _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  exact fun _ => BankTrace.writable _ _

theorem silent (p len height : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :
    Silent (run p len height xs packed) := by
  rw [CancelGateResult.parts]
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fixed _ _ _)
  intro
  unfold CancelGate.access
  iterate 2
    apply BankTrace.bind (BankTrace.require _ _)
    intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

/-- Failed validation leaves the observable trace alone. This makes
no assertion about abandoned stack allocations. -/
theorem rejected (h : CancelGateRaw.Runtime s p xs len e)
    (bad : ¬ Ready s p xs len height e packed) :
    ∃ code t, run p len height xs packed s = .err code t ∧ traceOf t = traceOf s := by
  have trace := silent p len height xs packed s
  cases op : run p len height xs packed s with
  | err code t =>
    rw [op] at trace
    exact ⟨code,t,rfl,trace⟩
  | ok _ t => exact (bad ((CancelGateResult.checked h height packed).iff.mp ⟨t,op⟩)).elim

end Program.CancelGateQuiet
