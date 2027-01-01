import ReceiptFinalBank
import ReceiptFinalMove
import ReceiptFinalSplit

namespace Program.ReceiptFinalDispatch
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptFinalHistorical
open ReceiptFinalData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath (val)
open ReceiptFinalFields (Field piece)
open ReceiptFinalReserve (funds claimsChecked)
open SweepFeesEligible (load requireStep)
open LaneEndSigns (wordNat)

open ReceiptFinalOffer (amountWord dustWord release one dust encoded finish)
open ReceiptFinalSpace (Space)
open SweepFeesMath (plus minus)

open ReceiptFinalBank (Bank Prepared start)
open ReceiptFinalWire (init)
open ReceiptFinalCover (check process close transfer limits refundTo)
open ReceiptFinalToken (Refund returnPayment)
open ReceiptFinalMove (verify)
open BankWire (message)
open CollectSequence (bind)
open CashPacket (invoke)

def complete (q : Slots) (b : Bundle) : SolanaM Unit := do
  verify q b
  limits q b
  refundTo q b
  close q b

theorem chain {f g : SolanaM Unit} (eq : f s = g t) (k : Unit → SolanaM Unit) :
    (f >>= k) s = (g >>= k) t := by
  simp only [Bind.bind,SolanaM.bind,eq]

theorem first (im : Data s q msg b) (w : Width b) (a : eligible b)
    (back : backing b) (pos : 0 < refund b) :
    finish q b s = (do returnPayment q b;complete q b : SolanaM Unit) s := by
  have paid := ReceiptFinalMove.positive a pos
  rw [ReceiptFinalCover.split a,bind ((ReceiptFinalCover.checked im w a).mpr ⟨back,rfl⟩)]
  simp only [process,paid,ite_true,GovernRole.assoc]
  have call := ReceiptFinalMove.sent im w a pos
  exact (chain call _).trans (by simp only [complete,GovernRole.assoc])

structure Reached (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (b : Bundle) (t u : SvmState) (x : Ptr) : Prop where
  prefixOp : init (slots p len xs) s = .ok () t
  ready : Prepared s t (slots p len xs) rt (message s p xs len) b
  packet : Refund t u x (slots p len xs) b
  step : ReceiptFinal.entry p s =
    (do invoke x (CashSigner.group t) 1
        complete (slots p len xs) b : SolanaM Unit) u

/-- A positive refund reaches the exact Token invocation before the late
journal and settlement checks. The premise excludes unsuccessful setup
but does not require Token or any of those checks to accept. -/
theorem issued (h : Bank s p len xs rt b.list)
    (yes : planned rt (message s p xs len) b) (pos : 0 < refund b) :
    ∃ t u x, Reached s p len xs rt b t u x := by
  obtain ⟨sel,d,hd,links,a,back⟩ := yes
  obtain ⟨t,op,ready⟩ := start h sel ⟨d,hd,links⟩
  have level := ready.depth
  have w := ReceiptFinalData.width hd
  obtain ⟨x,u,packet⟩ := ReceiptFinalToken.refundIssued ready.data w ready.space (by omega) ready.high
  refine ⟨t,u,x,op,ready,packet,?_⟩
  have count := ReceiptFinalInput.count h.wire
  have tag : ReceiptFinalWire.Selector s p xs len := sel
  rw [ReceiptFinalWire.decode h.wire.bank,ite_eq_left tag,ite_eq_left (Nat.le_of_eq count.symm),
    ite_eq_left count,ReceiptFinalWire.parsed h.wire.bank count,
    ReceiptFinalWire.route,bind op,ReceiptFinalOffer.selected ready.data w a,first ready.data w a back pos]
  exact chain packet.opEq _

end Program.ReceiptFinalDispatch
