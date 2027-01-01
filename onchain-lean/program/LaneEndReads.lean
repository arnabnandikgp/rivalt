import LaneEndOwnerRow
import BankActiveProbe

namespace Program.LaneEndReads
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput OwnerScratch
open AccountView (dataPtr keyPtr)
variable {m p b r n q pid bump dest : Ptr} {bytes : Nat} {id : Key}

open BankActiveProbe (ReadOnly)
open LaneEndOwnerRow

theorem cmp (a b : Ptr) : ReadOnly (pubkeyEq a b) := by
  intro s
  have yes : pubkeyEq a b s = .ok (decide (readPubkey s a = readPubkey s b)) s :=
    (pubkeyEq_ok_iff ..).mpr ⟨rfl,rfl⟩
  rw [yes]

theorem sameKey (a b code : Ptr) : ReadOnly (requireKeyEq a b code) :=
  BankActiveProbe.bind (cmp a b) (fun _ => BankActiveProbe.check _ _)

theorem writable (a code : Ptr) : ReadOnly (requireWritable a code) := by
  unfold requireWritable AccountView.requireWritable
  exact BankActiveProbe.bind (by intro s;rfl) fun _ => BankActiveProbe.check _ _

theorem header (a pid size tag : Ptr) : ReadOnly (LaneEndResidual.read a pid size tag) := by
  unfold LaneEndResidual.read
  repeat' first
    | exact sameKey _ _ _
    | exact BankActiveProbe.check _ _
    | (refine BankActiveProbe.bind ?_ ?_)
    | (intro s;rfl)
    | intro _

theorem checkFields (m r : Ptr) : ReadOnly (fields m r) := by
  unfold LaneEndOwnerRow.fields
  repeat' first
    | exact sameKey _ _ _
    | exact BankActiveProbe.check _ _
    | (refine BankActiveProbe.bind ?_ ?_)
    | (intro s;rfl)
    | intro _

theorem loadRow (m a pid : Ptr) : ReadOnly (load m a pid) := by
  unfold load
  exact BankActiveProbe.bind (writable a 6028) fun _ =>
    BankActiveProbe.bind (header _ _ _ _) fun _ => checkFields _ _

theorem refused {a : Ptr} {row : Raw} {e : FirmRule.Env}
    (base : BytesAt s m ma.data) (ms : ma.data.length = 1698)
    (v : LaneEndWitnessHeader.View s a row) (program : Address.Stored s pid e.clearing)
    (no : valid e ma row = false) :
    ∃ code, load m a pid s = .err code s := by
  have undo := loadRow m a pid s
  cases step : load m a pid s with
  | ok out post =>
    have yes := (loaded base ms v program).mp step
    rw [no] at yes
    cases yes.1
  | err code post =>
    rw [step] at undo
    exact ⟨code,by rw [show post = s from undo]⟩

end Program.LaneEndReads
