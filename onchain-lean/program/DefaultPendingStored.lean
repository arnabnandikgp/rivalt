import DefaultPendingPublish

namespace Program.DefaultPendingStored
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width)
open DefaultPendingPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open DefaultPendingSpace (Layout)
open DefaultPendingHeader (Images)
open DefaultPendingAllocation (System Staged)
open BankSetupMap (Outside)
open MarketReservesRule (price)
open CreateBank (funds)
variable {z : SvmState}

/-- Besides the record and creation cost, only the risk entry changes.
The caller, position, record, page and all funded allocations are framed. -/
structure Written (s z : SvmState) (q : Slots) (rt : Runtime)
    (msg : Bytes) (b : Bundle) (k : UInt8) : Prop where
  debit : funds z q.g = b.g.funds.toNat - price rt b.dst 198
  credit : funds z q.dst = price rt b.dst 198 + b.dst.funds.toNat
  conserved : funds z q.g + funds z q.dst = b.g.funds.toNat + b.dst.funds.toNat
  owner : BytesAt z (ownerPtr q.dst) (asBytes rt.env.program)
  size : z.readU64 (q.dst+ABI.accDataLenOffset) = 198
  payload : BytesAt z (dataPtr q.dst) (evidence s.slot b k)
  risk : BytesAt z (dataPtr q.risk) (updated b.risk.raw)
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside q.g q.dst 198 j →
    ¬inSpanNat (dataPtr q.risk) b.risk.raw.data.length j → z.mem j = s.mem j
  events : z.logs = (OwnerTriple.logged s [event b]).logs

theorem written (im : Images s q rt b) (lay : Layout q b) (svc : System s q rt msg b)
    (head : header rt b) (call : DefaultPendingWire.allocate q s = .ok k t)
    (effect : DefaultPendingPublish.Effect t z q b s.slot k) :
    Written s z q rt msg b k := by
  have stage := (DefaultPendingAllocation.applied im head svc call).2
  obtain ⟨pay,dst,net⟩ := DefaultPendingAllocation.funded im head svc call
  have low := im.g.info.above
  have le := stage.2.stack
  have coin := lay.coin
  have left := lay.left
  have key := lay.key
  have owner := lay.owner
  have balance := lay.balance
  have size := lay.size
  have target := lay.target
  have last := lay.last
  have limit := q.ix.toNat_lt
  have rlo := lay.risk.left
  have rmid := lay.risk.mid
  have rhi := lay.riskBeforeKey
  have word (p : Ptr) (hi : t.stackSp.toNat ≤ p.toNat)
      (before : p.toNat+8 ≤ (dataPtr q.dst).toNat)
      (apart : p.toNat+8 ≤ (dataPtr q.risk).toNat ∨
        (dataPtr q.risk).toNat+b.risk.raw.data.length ≤ p.toNat) : z.readU64 p = t.readU64 p := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact effect.keep j (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  have payer : funds z q.g = funds t q.g := by
    unfold funds
    rw [word _ (by omega) (by omega) (by omega)]
  have receiver : funds z q.dst = funds t q.dst := by
    unfold funds
    rw [word _ (by omega) (by omega) (by omega)]
  refine ⟨payer.trans pay,receiver.trans dst,by rw [payer,receiver];exact net,
    FundEvent.move stage.1.owner.bytes ?_,(word _ (by omega) (by omega) (by omega)).trans stage.1.length,
    effect.payload,effect.risk,?_,?_⟩
  · intro j lo hi
    rw [asBytes,width] at hi
    exact effect.keep j (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  · intro j hi away other
    have outside := away.2
    rw [show (198:Ptr).toNat = 198 by rfl] at outside
    exact (effect.keep j (by omega) (by unfold inSpanNat at *;omega) other).trans (stage.2.keep j hi away)
  · have trace := effect.trace
    simp only [traceOf,Prod.mk.injEq,OwnerTriple.logged] at trace
    simp only [OwnerTriple.logged,trace.2.2.1,stage.2.logs]

end Program.DefaultPendingStored
