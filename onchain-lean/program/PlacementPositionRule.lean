import PlacementPositionFind
import PlaceIsolated

namespace Program.PlacementPositionRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankTail (rest count)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {keys : Nat → Key} {k : Key} {b : UInt8} {used : Nat} {mask : Ptr}
open PlacementBankTail (Tail)
open PlacementBankWitness (index)
variable {ip : Raw} {i clock : Ptr}
open PlacementChosen (cursor Chosen)
open Governance (field asBytes)

def address (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  PlacementAddresses.isolated (OwnerPair.program p xs len) (keyPtr (accPtr p xs 7))
    (dataPtr (cursor p xs i)) (keyPtr (cursor p xs i))

def Service (t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr)
    (e : Governance.Env) (ma ip : Raw) :=
  PlacementPositionFind.address t (OwnerPair.program p xs len) (keyPtr (accPtr p xs 7))
    (dataPtr (cursor p xs i)) = (e.derive (PlacementPositionFind.seeds ma ip)).map Prod.fst

def Named (e : Governance.Env) (ma ip : Raw) :=
  (e.derive (PlacementPositionFind.seeds ma ip)).map Prod.fst = some ip.account.key

def read (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  PlacePosition.isolated (keyPtr (accPtr p xs 7)) (keyPtr (cursor p xs i))
    (dataPtr (cursor p xs i)) (dataPtr (accPtr p xs 8)) (dataPtr (accPtr p xs 3))

/-- Clearing uses the market from the listing for the address. The
position's four bytes agree at every successful isolated read. -/
theorem sameMarket {ma rec market : Raw} (size : ip.data.length = 157)
    (width : market.data.length = 83) (ok : PlaceIsolated.Bound ma.account.key ip rec market) :
    PlacementPositionFind.seeds ma ip =
      [[105,115,111],asBytes ma.account.key,field market 42 4,field ip 42 2] := by
  have eq : decode (field ip 53 4) = decode (field market 42 4) := ok.2.2.2.2.1
  have x := (Output.recover (field ip 53 4)).2
  have y := (Output.recover (field market 42 4)).2
  rw [show (field ip 53 4).length = 4 by simp [field,size],eq] at x
  rw [show (field market 42 4).length = 4 by simp [field,width]] at y
  rw [PlacementPositionFind.seeds,x.symm.trans y]

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys) (fr : Frame s t used)
    (selected : Chosen s p xs e i ip)
include h ready tail fr selected

theorem checked (room : 112 ≤ t.stackSp.toNat)
    (svc : Service t p len xs i e (rows s p xs).ma ip) :
    GovernCheck.Spec t (address p len xs i t) 112 (Named e (rows s p xs).ma ip) := by
  have im := (PlacementChosen.located h ready tail fr selected).2
  apply GovernCheck.change (PlacementPositionFind.checked room im.info.address)
  unfold Service at svc
  rw [svc,Named]

theorem generation {gen : Ptr} : read p xs i t = .ok gen u ↔
    PlaceIsolated.Bound (rows s p xs).ma.account.key ip (rows s p xs).exec (rows s p xs).market ∧
    gen = word ip 129 ∧ u = t := by
  have v := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  have im := (PlacementChosen.located h ready tail fr selected).2
  exact PlaceIsolated.isolated (keyAfter v.ma.info.address fr).bytes.data im.info.address.bytes.data
    im.bytes selected.2.2.2.2.2.1 (after v.exec fr).bytes (Nat.le_of_eq v.execSize.symm)
    (after v.market fr).bytes (Nat.le_of_eq v.marketSize.symm)

end Program.PlacementPositionRule
