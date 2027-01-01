import PlacementPositionRule
import PlacementPageFind

namespace Program.PlacementPositionRoute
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
open PlacementPositionRule (address Named)
open PlacementPackedEntry (next)
variable {w z : SvmState} {gen : Ptr}

def resume (s t : SvmState) (p len clock : Ptr) (xs : List SerializedAccSpec)
    (used i position : Ptr) : SolanaM Unit := do
  let x := slots p xs len
  let active := true
  let indexed := true
  let ix := OwnerPair.message p xs
  let dst := dataPtr x.order
  let key := keyPtr x.order
  let margin := keyPtr x.ma
  let signing := dataPtr x.sig
  let listing := dataPtr x.market
  let actor := keyPtr x.actor
  let ma := dataPtr x.ma
  let r := dataPtr x.exec
  let snap := dataPtr x.risk
  let st := dataPtr x.status
  let layout := dataPtr x.layout
  let first := accPtr p xs 10
  let n := count xs
  let pid := x.pid
  let endArgs := endArgs s p xs len
  let derived := buffer t
  let ip := AccountView.dataPtr position
  let address := AccountView.keyPtr position
  PlacementAddresses.isolated pid margin ip address
  let bump ← PlacementAddresses.page derived pid margin address (dst+106)
  let ctx ← if indexed then do
    let p ← stackAlloc 424
    PlacementDeparture.setup p pid first n (used ||| (1 <<< i))
    pure p
  else pure 0
  let height ← loadU64 clock 0
  let now ← loadU64 clock 32
  let prior ← if indexed then
    PageOrderRequest.checkWith ix len dst margin address ip key derived signing listing actor
      ma r snap height now bump (do
        TradeSnapshot.verify st snap height now
        let gen ← PlacePosition.isolated margin address ip r listing
        PlacementDeparture.prepare ctx r ip layout
        pure gen)
  else
    PageOrderRequest.check ix len dst margin address ip key derived signing listing actor
      ma r snap st height now bump
  if !indexed then PlacementAddresses.isolatedRecord layout r
  PlacementFlat.post active indexed ctx ma r ip dst ix endArgs actor margin snap prior true
    (PlacementExtras.complete n (used ||| (1 <<< i)))
theorem parts (s t : SvmState) (p len clock : Ptr) (xs : List SerializedAccSpec) (mask : Ptr) :
    next s t p len clock xs mask = (do
      let i ← index p len xs
      let position ← Input.skipAccounts (accPtr p xs 10) i
      resume s t p len clock xs mask i position : SolanaM Unit) := by
  rfl

def page (p len : Ptr) (xs : List SerializedAccSpec) (dest i : Ptr) :=
  PlacementAddresses.page dest (OwnerPair.program p xs len) (keyPtr (accPtr p xs 7))
    (keyPtr (cursor p xs i)) (dataPtr (accPtr p xs 9)+106)

def init (p len : Ptr) (xs : List SerializedAccSpec) (mask i : Ptr) : SolanaM Ptr := do
  let ctx ← stackAlloc 424
  PlacementDeparture.setup ctx (OwnerPair.program p xs len) (accPtr p xs 10)
    (count xs) (mask ||| (1 <<< i))
  pure ctx

def request (s t : SvmState) (p len clock : Ptr) (xs : List SerializedAccSpec)
    (mask i ctx : Ptr) (bump : UInt8) : SolanaM Unit := do
  let x := slots p xs len
  let ix := OwnerPair.message p xs
  let pos := cursor p xs i
  let fin := keyPtr pos
  let slot ← loadU64 clock 0
  let now ← loadU64 clock 32
  let prior ← PageOrderRequest.checkWith ix len (dataPtr x.order) (keyPtr x.ma) fin
    (dataPtr pos) (keyPtr x.order) (buffer t) (dataPtr x.sig) (dataPtr x.market)
    (keyPtr x.actor) (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.risk) slot now bump (do
      TradeSnapshot.verify (dataPtr x.status) (dataPtr x.risk) slot now
      let gen ← PlacePosition.isolated (keyPtr x.ma) fin (dataPtr pos) (dataPtr x.exec) (dataPtr x.market)
      PlacementDeparture.prepare ctx (dataPtr x.exec) (dataPtr pos) (dataPtr x.layout)
      pure gen)
  PlacementFlat.post true true ctx (dataPtr x.ma) (dataPtr x.exec) (dataPtr pos)
    (dataPtr x.order) ix (endArgs s p xs len) (keyPtr x.actor) (keyPtr x.ma)
    (dataPtr x.risk) prior true (PlacementExtras.complete (count xs) (mask ||| (1 <<< i)))

def start (s t : SvmState) (p len clock : Ptr) (xs : List SerializedAccSpec) (mask i : Ptr) :
    SolanaM Unit := do
  let bump ← page p len xs (buffer t) i
  let ctx ← init p len xs mask i
  request s t p len clock xs mask i ctx bump

/-- Specialize only the indexed branch. Keep the callbacks abstract so that
reducing the branch never evaluates the placement or the legacy check. -/
theorem indexedPath (set : Ptr → SolanaM Unit) (clock : Ptr)
    (check other : Ptr → Ptr → Ptr → SolanaM Ptr) (legacy : SolanaM Unit)
    (finish : Ptr → Ptr → SolanaM Unit) :
    (do
      let indexed := true
      let ctx ← if indexed then do
        let q ← stackAlloc 424
        set q
        pure q
      else pure 0
      let height ← loadU64 clock 0
      let now ← loadU64 clock 32
      let prior ← if indexed then check ctx height now else other ctx height now
      if !indexed then legacy
      finish ctx prior : SolanaM Unit) =
    ((do
      let q ← stackAlloc 424
      set q
      pure q : SolanaM Ptr) >>= fun ctx => do
        let height ← loadU64 clock 0
        let now ← loadU64 clock 32
        let prior ← check ctx height now
        finish ctx prior) := by
  simp only [↓reduceIte,Bool.not_true,Bool.false_eq_true,GovernRole.assoc,CreateInvoke.pureBind]

theorem normalized (s t : SvmState) (p len clock : Ptr) (xs : List SerializedAccSpec)
    (mask i : Ptr) :
    resume s t p len clock xs mask i (cursor p xs i) =
      (address p len xs i >>= fun _ => start s t p len clock xs mask i) := by
  let x := slots p xs len
  let ip := dataPtr (cursor p xs i)
  let fin := keyPtr (cursor p xs i)
  let ma := keyPtr x.ma
  apply congrArg (fun k : Unit → SolanaM Unit => address p len xs i >>= k)
  funext _
  apply congrArg (fun k : UInt8 → SolanaM Unit => page p len xs (buffer t) i >>= k)
  funext bump
  exact indexedPath
    (fun ctx => PlacementDeparture.setup ctx x.pid (accPtr p xs 10) (count xs) (mask ||| (1 <<< i)))
    clock
    (fun ctx height now => PageOrderRequest.checkWith (OwnerPair.message p xs) len
      (dataPtr x.order) ma fin ip (keyPtr x.order) (buffer t) (dataPtr x.sig)
      (dataPtr x.market) (keyPtr x.actor) (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.risk)
      height now bump (do
        TradeSnapshot.verify (dataPtr x.status) (dataPtr x.risk) height now
        let gen ← PlacePosition.isolated ma fin ip (dataPtr x.exec) (dataPtr x.market)
        PlacementDeparture.prepare ctx (dataPtr x.exec) ip (dataPtr x.layout)
        pure gen))
    (fun _ height now => PageOrderRequest.check (OwnerPair.message p xs) len
      (dataPtr x.order) ma fin ip (keyPtr x.order) (buffer t) (dataPtr x.sig)
      (dataPtr x.market) (keyPtr x.actor) (dataPtr x.ma) (dataPtr x.exec) (dataPtr x.risk)
      (dataPtr x.status) height now bump)
    (PlacementAddresses.isolatedRecord (dataPtr x.layout) (dataPtr x.exec))
    (fun ctx prior => PlacementFlat.post true true ctx (dataPtr x.ma) (dataPtr x.exec)
      ip (dataPtr x.order) (OwnerPair.message p xs) (endArgs s p xs len) (keyPtr x.actor)
      ma (dataPtr x.risk) prior true (PlacementExtras.complete (count xs) (mask ||| (1 <<< i))))

theorem selected (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (fr : Frame s v used) (chosen : Chosen s p xs e i ip) :
    next s t p len clock xs mask v =
      (address p len xs i >>= fun _ => start s t p len clock xs mask i) v := by
  have lookup : index p len xs v = .ok i v :=
    (PlacementChosen.decision h ready tail fr).mpr ⟨⟨ip,chosen⟩,rfl⟩
  have hit := (PlacementChosen.located h ready tail fr chosen).1
  rw [parts,bind lookup,bind hit,normalized]

end Program.PlacementPositionRoute
