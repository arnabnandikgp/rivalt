import PlacementPackedDecision

namespace Program.PlacementPackedEntry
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
open PlacementBankOrder (branch)
open PlacementPackedCheck (step)
open PlacementFlat (post)

def remaining (active indexed : Bool) (ix len dst key margin signing listing actor ma r snap st
    layout clock first n pid endArgs derived used : Ptr) : SolanaM Unit := do
  let i ← PlacementExtras.index first n (r+10) pid
  let position ← Input.skipAccounts first i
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
  post active indexed ctx ma r ip dst ix endArgs actor margin snap prior true
    (PlacementExtras.complete n (used ||| (1 <<< i)))

def next (s t : SvmState) (p len clock : Ptr) (xs : List SerializedAccSpec) (used : Ptr) :=
  let x := slots p xs len
  remaining true true (OwnerPair.message p xs) len (dataPtr x.order) (keyPtr x.order)
    (keyPtr x.ma) (dataPtr x.sig) (dataPtr x.market)
    (keyPtr x.actor) (dataPtr x.ma) (dataPtr x.exec)
    (dataPtr x.risk) (dataPtr x.status) (dataPtr x.layout) clock
    (accPtr p xs 10) (count xs) x.pid (endArgs s p xs len) (buffer t) used

theorem conditional {α β : Type} (cond : Prop) [Decidable cond] (a b : SolanaM α)
    (k : α → SolanaM β) : ((if cond then a else b) >>= k) =
      (if cond then a >>= k else b >>= k) := by
  split <;> rfl

theorem parts (p len clock : Ptr) (xs : List SerializedAccSpec) :
    branch p len xs true clock = (do
      let last ← PlaceWire.decode (OwnerPair.message p xs) len true
      let dest ← stackAlloc 40
      let used ← PlacementPackedCheck.check p len xs dest last
      let x := slots p xs len
      remaining true true (OwnerPair.message p xs) len (dataPtr x.order) (keyPtr x.order)
        (keyPtr x.ma) (dataPtr x.sig) (dataPtr x.market)
        (keyPtr x.actor) (dataPtr x.ma) (dataPtr x.exec)
        (dataPtr x.risk) (dataPtr x.status) (dataPtr x.layout) clock
        (accPtr p xs 10) (count xs) x.pid last dest used : SolanaM Unit) := by
  simp only [PlacementPackedCheck.check,GovernRole.assoc,conditional,CreateInvoke.pureBind]
  rfl

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (fr : Frame s t 792)
include h ready fr

theorem split (clock : Ptr) :
    branch p len xs true clock t = .ok () u ↔
      ∃ mask v, step s t p xs len = .ok mask v ∧ next s t p len clock xs mask v = .ok () u := by
  have decode := PlacementBranchStart.decode h.bank ready.2.1.1 fr
  rw [parts,bind decode,bind (PlacementBranchStart.allocated t),bind_ok_iff]
  rfl

end Program.PlacementPackedEntry
