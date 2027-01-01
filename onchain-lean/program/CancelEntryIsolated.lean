import CancelEntryReached
import CancelIsolatedResult
import CancelIsolatedRefused

namespace Program.CancelEntryIsolated
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows headers)
open BankReleaseTail (Fresh flag)
open CancelWitnessTail (Clean)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height tail code : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed corrected : Bool}
open CancelClockLookup (lookup number addr order)
open CancelEntryDispatch (markers start)
open CancelIsolatedIndex (count)
open CancelClockService (slot now)
open MakerClock (ptr stamp)
open CancelEntryRoute (direct afterGate handoff)
open CancelEntry (run)
open MakerRoute (num countEq)
open CancelEntryParse (parse few)
open CancelClockResult (Handoff)
open CancelEntryReached (Reached)
open CancelIsolatedBank (load position Hit Valid Service)
open CancelIsolatedResult (Loaded)
open CancelIsolatedIndex (cursor)
open CancelIsolatedPath (prior commit persist)
open CancelRightsTime (due)
variable {i : Ptr} {w : SvmState} {keys : Nat → Key}

def expired (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (packed : Bool) :=
  due (order s p xs packed (number s p len xs packed)) 0 e.clock.slot e.clock.time

def resume (corrected packed : Bool) (p len tail i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (s u : SvmState) (acc : Ptr) : SolanaM Unit := do
  let a := slots p xs len
  let ip := dataPtr acc
  let r := dataPtr a.exec
  let m := dataPtr a.ma
  let layout := dataPtr a.layout
  let revision := CancelShape.revision (BankWire.message s p xs len)
  let ctx ← stackAlloc 424
  PlacementMarkets.setup ctx a.dom a.pid (accPtr p xs 7) (count xs) (ptr u)
  storeU64 ctx 32 (1 <<< i)
  prior ctx r ip layout
  let total ← loadU64 ip 137
  CancelFunds.active tail
  let dueNow := expired s p len xs e packed
  if ← CancelRights.keeper corrected (keyPtr a.actor) m (now u) dueNow then
    CancelKeeperWalk.isolated ctx ip total
  let next ← commit ctx m r ip layout tail revision total
  persist (dataPtr a.order) (number s p len xs packed) tail revision next dueNow packed

def select (corrected packed : Bool) (p len tail : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (s u : SvmState) : SolanaM Unit := do
  let i ← load p len xs
  let acc ← Input.skipAccounts (accPtr p xs 7) i
  resume corrected packed p len tail i xs e s u acc

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (mode : byte (rows s p xs).ma 78 = 0)
include h got mode

theorem route : CancelEntry.run corrected p height s =
    select corrected packed p len tail xs e s u (stamp u) := by
  rw [CancelEntryReached.split h got,direct]
  dsimp only [CancelEntryRoute.finish,slots]
  rw [bind got.fixed.bank.mode,beq_iff_eq.mpr mode,ite_eq_left rfl,CancelIsolatedPath.run,
    bind got.fixed.due]
  rfl

theorem stopped (no : load p len xs (stamp u) = .err code v) :
    CancelEntry.run corrected p height s = .err code v ∧ traceOf v = traceOf s := by
  rw [route h got mode,select,CollectSequence.refused no]
  exact ⟨rfl,(CancelIsolatedRefused.quiet no).trans got.fixed.bank.frame.trace⟩

end Program.CancelEntryIsolated
