import PlacementIndividualInputs
import PlacementIndividualPrice

namespace Program.PlacementIndividualRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail rest count)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankClock (Read)
open MakerClock (ptr stamp)
open CollectSequence (bind refused)
open CollectRows (Book)
open AccountImage (KeyAt)
open PlacementIndividualFrame (Layout)
open PlacementIndividualLink (Environment)
open PlacementIndividualCallback (Input)
variable {s t u v w z : SvmState} {p len height ctx prior : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {rt : StartRule.Runtime}
    {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {k : Key} {bump : UInt8} {n : Nat}

open PlacementIndividualBank (book Located)
open PlacementLegacyFind (answer)
variable {aux : Ptr}

open PlacementIndividualImages (Images seeds)
open PlacementCrossSetup (Inputs staged)
open PlacementIndividualBank (table)
open CollectTable (input)

open PlacementIndividualSetup (base allocated state initial)
open PlacementIndividualLink (selected)
open PlacementCrossPrefix (Built)
open PlacementCrossVisit (ordinal)

open PlacementIndividualInputs (Mapping Prepared)
open PlacementBankOrder (branch)
open PlacementIndividualApproval (request)
open PlacementIndividualPrice (post)
variable {last used slot aggregate total : Ptr}

def commit (p len : Ptr) (xs : List SerializedAccSpec)
    (last prior used slot aggregate total : Ptr) : SolanaM Unit := do
  let x := slots p xs len
  let dst := dataPtr x.order
  let ix := OwnerPair.message p xs
  let rev ← loadU64 last 0
  let id ← loadU64 dst 42
  let gen ← loadU64 ix 108
  let bump ← loadU8 dst 9
  let m ← loadU32 dst 197
  let opening := (← loadU8 (dst+201+44*m.toUInt64) 56) == 0
  SolanaM.require (rev != 0xffffffffffffffff) 6025
  SolanaM.require (prior <= aggregate) 6013
  let held := total-prior
  let risk := held-(← loadU64 ix 84)
  PlacementPosting.book (dataPtr x.ma) (dataPtr x.exec) slot (aggregate-prior) held total false
    opening (PlacementExtras.complete (count xs) used)
  PlacementOutput.write dst ix (keyPtr x.ma) (dataPtr x.exec) (keyPtr x.actor)
    id gen (rev+1) risk total bump false

def order (t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (ctx slot now : Ptr) (bump : UInt8) :=
  let x := slots p xs len
  request (OwnerPair.message p xs) len (dataPtr x.order) (keyPtr x.ma) (keyPtr x.order)
    (buffer (stamp t)) (dataPtr x.sig) (dataPtr x.market) (keyPtr x.actor)
    (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.risk) (dataPtr x.status) slot now ctx bump

def start (t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (last : Ptr)
    (bump : UInt8) : SolanaM Unit := do
  let x := slots p xs len
  let ctx ← stackAlloc 256
  PlacementMarkets.setup ctx x.dom x.pid (accPtr p xs 10) (count xs) (ptr t)
  let slot ← loadU64 (ptr t) 0
  let now ← loadU64 (ptr t) 32
  let prior ← order t p len xs ctx slot now bump
  post ctx (dataPtr x.ma) (OwnerPair.message p xs) (dataPtr x.risk) prior
    (commit p len xs last prior)

def legacy (t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  PlacementAddresses.legacy (buffer (stamp t)) (OwnerPair.program p xs len)
    (keyPtr (accPtr p xs 7)) (dataPtr (accPtr p xs 9)+42)

def result (t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  answer (prepared (stamp t)) (buffer (stamp t)) (OwnerPair.program p xs len)
    (keyPtr (accPtr p xs 7)) (dataPtr (accPtr p xs 9)+42)

theorem parts (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false) (rd : Read s t e) :
    branch p len xs false (ptr t) (stamp t) =
      (legacy t p len xs >>= start t p len xs (endArgs s p xs len)) (prepared (stamp t)) := by
  simp only [branch,Bool.false_eq_true,ite_false,PlacementFlat.portfolio]
  rw [bind (PlacementBranchStart.decode h.bank ready.2.1.1 rd.frame),
    bind (PlacementBranchStart.allocated (stamp t))]
  rfl

theorem started (s t z : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (bump : UInt8) :
    let a := state z p len xs (ptr t)
    let x := slots p xs len
    start t p len xs (endArgs s p xs len) bump z =
      (order t p len xs (base z) (a.readU64 (ptr t)) (a.readU64 (ptr t+32)) bump >>=
        fun prior => post (base z) (dataPtr x.ma) (OwnerPair.message p xs) (dataPtr x.risk)
          prior (commit p len xs (endArgs s p xs len) prior)) a := by
  have alloc : stackAlloc 256 z = .ok (base z) (allocated z) := rfl
  rw [start,bind alloc,bind (PlacementCrossSetup.initialized ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),UInt64.add_zero]
  rfl

end Program.PlacementIndividualRoute
