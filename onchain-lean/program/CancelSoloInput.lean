import CancelSoloClock

namespace Program.CancelSoloInput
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
open CollectView (View)
open CancelEntryIsolated (resume expired)
open CancelIsolatedPath (prior commit persist)
open CancelClockLookup (number)
open CancelClockService (now)
open CancelPriorBank (state)
variable {z post : SvmState} {ctx : Ptr}
open CancelPriorStart (before finish)
open CancelClockLookup (order addr)
open IndividualRead (terms Codec)
open PackedBytes (atOffset)
open RestingBalance (opened)


open CancelSoloRule (Request Eligible)
open CancelSoloLaunch (Ready Service)
open CancelFinishBranch (assess required)
open PlacementMemberKeep (Local)
open CancelIsolatedSelection (Chosen)
variable {supply : RiskWire.Keys} {dom pid first num clock : Ptr}

def request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr)
    (e : Governance.Env) (supply : RiskWire.Keys) : Request :=
  ⟨e,(rows s p xs).dom,position s p xs i,rest s p xs,supply⟩

def Canonical (r : Request) :=
  let id := Governance.field r.position 53 4
  (∃ b, r.env.derive [Creation.seed "market",id] = some (r.keys.market,b)) ∧
  (∃ b, r.env.derive [Creation.seed "mstate",id] = some (r.keys.state,b)) ∧
  ∃ b, r.env.derive [Creation.seed "risk_snap",Governance.field r.domain 10 2,id] = some (r.keys.risk,b)

variable (h : CancelGateRaw.Runtime s p xs len e)
    (got : Reached s t u p len height tail xs e packed)
    (sel : Selected s u v p xs e i)
    (room : 1144 ≤ v.stackSp.toNat) (suffix : Tail xs keys)
    (chosen : Chosen s p xs e i)
    (pending : 0 < CancelMovementSlot.count (position s p xs i))
    (op : before p (base v) xs i (state v u p len xs i) = .ok () z)
include h got sel room suffix chosen pending op

theorem ready (supply : RiskWire.Keys) :
    Ready (request s p xs i e supply) z (base v) (dataPtr (cursor p xs i)) [target s p xs] := by
  have enough : 808 ≤ v.stackSp.toNat := by omega
  have fixed := got.fixed.bank.input
  have prior := CancelPriorBank.bank got sel enough
  obtain ⟨accepted,step,_⟩ := CancelPriorReceipt.receipt prior pending op
  have stored := CancelSoloClock.selected got sel enough step
  have view := PlacementMemberKeep.view (CancelPriorBank.view got sel enough h suffix chosen)
    prior.limit step
  have start := (CancelPriorBank.started got sel enough).1
  have level := start.level
  have delta := step.level
  have cost := CancelPriorGate.cost (state v u p len xs i) (dataPtr (cursor p xs i))
  obtain ⟨pre,⟨n,fr⟩,_⟩ := CancelFinishInput.result got sel enough h suffix chosen op
  have all := compose got.fixed.lookup.clock.frame (compose sel.frame fr)
  have im := CancelGateInput.images fixed
  have wit := CancelWalkBank.witness suffix got
  have tab : BankTable.Table s p xs len := ⟨h.bank.wire,h.bank.low,wit.original⟩
  have atDom := BankTable.bound tab fixed.dom.index
  have ge : 0x400000000 ≤ (accPtr p xs 1).toNat := atDom.base
  refine ⟨view,by omega,?_,?_,stored.clock,pre.position,prior.pos,pre.size,accepted.1.1⟩
  · rw [stored.address];exact CancelWalkBank.receiver h all
  · rw [stored.account]
    refine ⟨?_,FundEvent.move (keyAfter im.dom.info.address all).bytes (fun _ _ _ => rfl)⟩
    change 0x400000000 ≤ _
    rw [atDom.key];omega

theorem decision (svc : Service (request s p xs i e supply) z (base v) (dataPtr (cursor p xs i))) :
    (∃ w, assess s p (base v) xs i z = .ok () w) ↔ Eligible (request s p xs i e supply) := by
  have eq := CancelSoloLaunch.decision (ready h got sel room suffix chosen pending op supply) svc
  unfold assess
  rw [show CancelSoloRule.reserved (request s p xs i e supply) = word (position s p xs i) 137 from rfl] at eq
  exact eq

end Program.CancelSoloInput
