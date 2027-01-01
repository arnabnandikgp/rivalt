import FlatDefaultPrefix

namespace Program.FlatDefaultDispatch
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame)
open StartInput (Input)
open BankWire (message)
open FlatDefaultInput (Images identify)
open FlatDefaultData (Data Width)
open FlatDefaultSpace (Space)
open FlatDefaultWire (init run enter)
open AdlPermitLive (Clock stamp)
open GovernProof (Success)
variable {slot : Ptr} {ev : List Bytes}

open FlatDefaultDecision (rowsOf projected)
open FlatDefaultBank (Bank Prepared checked start planned)
open FlatDefaultRun (receipt)
open FlatDefaultEffect (Written)
open FlatDefaultRights (Conserved)
open FlatDefaultData (width)

open FlatDefaultDebt (low high)
open FlatDefaultReserve (finish atom returned)
open FlatDefaultOffer (plan check move close)
open FlatDefaultEligibility (identityChecked emptyChecked validChecked memberChecked currentChecked)
open CollectSequence (bind)
open SweepFeesEligible (load)

open FlatDefaultBalances (startIn startOut)
open FlatDefaultSeedsTable (payout)
open FlatDefaultPackets (Draw Refund returnPayment)
open CashPacket (invoke)
open FlatDefaultMove (tailOp)
variable {x : Ptr}

def complete (q : Slots) (b : Bundle) : SolanaM Unit := do
  FlatDefaultTests.tests q b
  FlatDefaultPost.post q b
  FlatDefaultEvent.emit q b

def afterDraw (q : Slots) (b : Bundle) : SolanaM Unit := do
  FlatDefault.balances q.v q.w (startIn b) (startOut b)
  tailOp q b
  complete q b

def afterRefund (q : Slots) (b : Bundle) : SolanaM Unit := do
  FlatDefault.balances q.v q.w (startIn b+returned b) (startOut b-returned b)
  complete q b

theorem chain {f g : SolanaM Unit} (eq : f s = g t) (k : Unit → SolanaM Unit) :
    (f >>= k) s = (g >>= k) t := by
  simp only [Bind.bind,SolanaM.bind,eq]

theorem first (im : Data s q msg b) (w : Width b) :
    finish q b s = (do payout q b;afterDraw q b : SolanaM Unit) s := by
  have a : s.readU64 (dataPtr q.v+64) = word b.v.raw 64 :=
    OwnerRead.wordAt im.v.bytes 64 (Nat.le_trans (by decide : 72 ≤ 165) w.v)
  have c : s.readU64 (dataPtr q.w+64) = word b.w.raw 64 :=
    OwnerRead.wordAt im.w.bytes 64 (Nat.le_trans (by decide : 72 ≤ 165) w.w)
  simp only [finish,close,move,FlatDefault.movement,GovernRole.assoc]
  rw [load,load,a,c]
  rfl

structure Reached (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (b : Bundle) (t u : SvmState) (x : Ptr) : Prop where
  prefixOp : init (slots p len xs) s = .ok () t
  ready : Prepared s t (slots p len xs) rt (message s p xs len) b
  packet : Draw (stamp t) u x (slots p len xs) b
  step : FlatDefault.entry p s =
    (do invoke x (FlatDefaultSeedsTable.group (stamp t)) 1
        afterDraw (slots p len xs) b : SolanaM Unit) u

/-- Enough to identify the draw packet before Token answers, even on a
Token rejection, a late counter refusal or a net movement of zero. -/
theorem issued (h : Bank s p len xs rt b.list)
    (yes : proposed rt s.slot (message s p xs len) b) :
    ∃ t u x, Reached s p len xs rt b t u x := by
  obtain ⟨sel,d,hd,links,flat,acc⟩ := yes
  obtain ⟨t,op,ready⟩ := start h sel ⟨d,hd,links⟩
  have level := ready.depth
  obtain ⟨x,u,packet⟩ := FlatDefaultPackets.issue ready.data (width hd) ready.space
    (by omega) ready.high
  refine ⟨t,u,x,op,ready,packet,?_⟩
  rw [FlatDefaultPrefix.reached h sel op flat acc,first ready.data (width hd)]
  exact chain packet.opEq _

/-- Only an accepted draw can reach the second call. A positive
refund uses the vault authority and reverses the two account roles. -/
theorem returnedToSource (h : Bank s p len xs rt b.list)
    (yes : proposed rt s.slot (message s p xs len) b) (tok : token b) (due : 0 < refund b) :
    ∃ t u v x, init (slots p len xs) s = .ok () t ∧
      payout (slots p len xs) b (stamp t) = .ok () u ∧
      Refund u v x (slots p len xs) b ∧ FlatDefault.entry p s =
        (do invoke x (CashSigner.group u) 1
            afterRefund (slots p len xs) b : SolanaM Unit) v := by
  obtain ⟨sel,d,hd,links,flat,acc⟩ := yes
  obtain ⟨t,op,ready⟩ := start h sel ⟨d,hd,links⟩
  have depth := ready.depth
  have high := ready.high
  have send := FlatDefaultToken.sent ready.data (width hd) ready.space (by omega) high
    (ready.token flat acc)
  obtain ⟨u,done⟩ := send.complete tok
  have draw := (send.committed done).2
  have level := draw.2.level
  have frame := FlatDefaultFrame.stable draw.1 (by omega)
  have image := FlatDefaultFrame.refundInput frame ready.space ready.data
  obtain ⟨x,v,packet⟩ := FlatDefaultPackets.refundIssued image (width hd) ready.space
    (by omega) (by omega)
  obtain ⟨a,c⟩ := FlatDefaultBalances.initial acc
  refine ⟨t,u,v,x,op,done,packet,?_⟩
  rw [FlatDefaultPrefix.reached h sel op flat acc,first ready.data (width hd),bind done,afterDraw,
    bind (FlatDefaultBalances.check draw.1 (width hd) a c),tailOp,
    ite_eq_left ((FlatDefaultMove.remainder acc).mpr due),GovernRole.assoc]
  exact chain packet.opEq _

end Program.FlatDefaultDispatch
