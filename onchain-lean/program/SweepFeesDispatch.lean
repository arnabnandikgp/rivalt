import SweepFeesSigned

namespace Program.SweepFeesDispatch
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame keyAfter)
open BankSlot (Slot)
open StartInput (Input)
open BankTable (descriptor member)
open SweepFeesInit (Images identify)
open SweepFeesWire (witnesses init)
variable {i j m : Nat} {r : Row}
open BankWire (message)
open SweepFeesWire (suffix route run)
open SweepFeesInput (Originals)
open SweepFeesEffect (Written)
open GovernProof (Success)
variable {ev : List Bytes}
open SweepFeesDecision (rowsOf attempted projected enter suffixOk)
open SweepFeesInput (images original initial)
open SweepFeesLayout (launch)
open SweepFeesPrepare (prepared)
open SweepFeesSettle (Launch)
open SweepFeesBank (Bank Prepared checked done start)
open SweepFeesEffect (observed)
open SweepFeesRun (receipt)
open SweepFeesFunds (Conserved conservation)
open CollectSequence (bind)
open SweepFeesFold (fold qty quantity)
open SweepFeesPending (pending counted)
open SweepFeesSettle (settle post)
open SweepFeesTail (tailOp)
open SweepFeesSigner (Sent)
open CashSigner (group)

def continuation (q : Slots) (b : Bundle) : SolanaM Unit := do
  SweepFeesToken.guard b
  TopUpInsuranceCredit.credit q.ins b.ins (amount b)
  post q b
  tailOp q b

def dispatched (s : SvmState) (q : Slots) (b : Bundle) (x : Ptr) : SolanaM Unit := do
  CashPacket.invoke x (group s) 1
  continuation q b

theorem invoke (head : header rt b) (ready : SweepFeesFold.Ready s q b)
    {x : Ptr} (sent : Sent s t q b x) : settle q b s = dispatched s q b x t := by
  have step := SweepFeesPay.read ready.balances head
  have chain {f g : SolanaM Unit} {a z : SvmState} (eq : f a = g z)
      (k : Unit → SolanaM Unit) : (f >>= k) a = (g >>= k) z := by
    simp only [Bind.bind,SolanaM.bind,eq]
  rw [settle,chain step,SweepFeesToken.send,GovernRole.assoc,GovernRole.assoc,
    dispatched,continuation]
  exact chain sent.op _

structure Reached (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (b : Bundle) (u v : SvmState) (x : Ptr) : Prop where
  prefixOps : ∃ a t, init (slots p len xs) s = .ok () a ∧
    witnesses (slots p len xs) a = .ok () t ∧ pending (slots p len xs) t = .ok (qty b) t ∧
    fold (slots p len xs) (qty b) t = .ok (amount b) u
  packet : Sent u v (slots p len xs) b x
  step : SweepFees.entry p s = dispatched u (slots p len xs) b x v

/-- The signed SPL call is already determined before Token answers.
In particular late overflow and sequence refusals preserve the attempted
packet. The two receipt logs are required only on commitment. -/
theorem issued (h : Bank s p len xs rt b.list)
    (model : called rt (message s p xs len) b.list = some (call b)) :
    ∃ u v x, Reached s p len xs b u v x := by
  obtain ⟨sel,d,hd,linked,keys,ok⟩ := SweepFeesDecision.calls.mp model
  obtain ⟨a,t,op,wit,ready⟩ := start h sel ⟨d,hd,linked,keys⟩
  have fr := (checked h sel op).2.2.2
  let q := slots p len xs
  have wire := h.wire.bank
  have count := SweepFeesInput.count h.wire
  have many : 11 ≤ xs.length := by omega
  have path : SweepFees.entry p s = run q t := by
    rw [SweepFeesWire.decode wire,ite_eq_left sel,ite_eq_left many,
      SweepFeesWire.parsed wire many,route,bind op]
    have size : UInt64.ofNat xs.length = 15 := by rw [count];rfl
    have g : SolanaM.require (UInt64.ofNat xs.length <= 75) 6011 a = .ok () a := by
      rw [size];rfl
    have e : SolanaM.require (UInt64.ofNat xs.length == 15) 6013 a = .ok () a := by
      rw [size];rfl
    rw [bind g,bind e,SweepFeesWire.next wire count fr,bind wit]
  have launch := ready.packet
  have n : pending q t = .ok (qty b) t :=
    (counted launch.slots keys.1).mpr ⟨quantity ok,rfl⟩
  obtain ⟨u,log,_⟩ := SweepFeesFolded.logged hd launch.ready.src (qty b) launch.ready.room
  have payment : fold q (qty b) t = .ok (amount b) u :=
    (SweepFeesFold.checked hd launch.ready (quantity ok)).mpr ⟨ok,rfl,log⟩
  have first := SweepFeesFold.emitted hd launch.ready ok log
  obtain ⟨src,input,_⟩ := SweepFeesSettle.shift launch first
  obtain ⟨x,v,sent⟩ := SweepFeesSigner.send input hd.1.1.2.2.1
  refine ⟨u,v,x,⟨a,t,op,wit,n,payment⟩,sent,?_⟩
  have parts : run q = (do
      let k ← pending q
      let y ← fold q k
      SweepFeesRun.tail q k y) := rfl
  rw [path,parts,bind n,bind payment]
  exact invoke hd src sent

end Program.SweepFeesDispatch
