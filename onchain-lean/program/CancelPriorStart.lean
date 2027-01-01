import CancelPriorBank

namespace Program.CancelPriorStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open CancelGateInput (slots rows)
open MakerClock (ptr stamp)
open CollectRows (Book)
open CollectTable (input)
open CancelIsolatedIndex (count rest Original)
open CancelEntryReached (Reached)
open BankTable (descriptor)
open PlacementContext (base Pointers)
variable {s t u v w : SvmState} {p len height tail : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {i : Ptr} {m n : Nat} {corrected packed : Bool}

open CollectSequence (bind refused)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position load target)
open CancelWalkBank (Tail)
open CancelPriorSetup (staged setup)
open CancelClockLookup (depth)
open CancelIsolatedResult (slot)
open CollectView (View)
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}

def before (p ctx : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  prior ctx (dataPtr (accPtr p xs 5)) (dataPtr (cursor p xs i)) (dataPtr (accPtr p xs 3))

def finish (corrected packed : Bool) (p len tail i : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (s u : SvmState) (ctx : Ptr) : SolanaM Unit := do
  let a := slots p xs len
  let ip := dataPtr (cursor p xs i)
  let m := dataPtr a.ma
  let total ← loadU64 ip 137
  CancelFunds.active tail
  let dueNow := expired s p len xs e packed
  if ← CancelRights.keeper corrected (keyPtr a.actor) m (now u) dueNow then
    CancelKeeperWalk.isolated ctx ip total
  let revision := CancelShape.revision (BankWire.message s p xs len)
  let next ← commit ctx m (dataPtr a.exec) ip (dataPtr a.layout) tail revision total
  persist (dataPtr a.order) (number s p len xs packed) tail revision next dueNow packed

theorem split :
    resume corrected packed p len tail i xs e s u (cursor p xs i) =
      (do
        let ctx ← setup (accPtr p xs 1) (OwnerPair.program p xs len) (accPtr p xs 7)
          (count xs) (ptr u) i
        before p ctx xs i
        finish corrected packed p len tail i xs e s u ctx : SolanaM Unit) := by
  simp only [resume,setup,before,finish,slots,GovernRole.assoc]
  rfl

theorem enter : resume corrected packed p len tail i xs e s u (cursor p xs i) v =
    (before p (base v) xs i >>= fun _ => finish corrected packed p len tail i xs e s u (base v))
      (state v u p len xs i) := by
  rw [split,bind CancelPriorSetup.run]
  rfl

end Program.CancelPriorStart
