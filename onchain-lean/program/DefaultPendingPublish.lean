import DefaultPendingMark
import DefaultPendingRemaining
import DefaultPendingEvent

namespace Program.DefaultPendingPublish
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
open DefaultPendingAllocation (Staged)
open DefaultPendingBody (Verified)
open DefaultPendingWire (publish)
open GovernInput (Frame below keyAfter)
variable {z : SvmState}

structure Input (t : SvmState) (q : Slots) (b : Bundle) (msg : Bytes) : Prop where
  data : Data t q b
  layout : Layout q b
  key : Address.Stored t (keyPtr q.dst) b.dst.raw.account.key
  low : t.stackSp.toNat ≤ (dataPtr q.dst).toNat
  ix : BytesAt t q.ix msg
  high : t.stackSp.toNat ≤ q.ix.toNat

theorem prepared (im : Images s q rt b) (lay : Layout q b) (stage : Staged s t q rt b)
    (ix : BytesAt s q.ix msg) (high : s.stackSp.toNat ≤ q.ix.toNat) :
    Input t q b msg := by
  have key := im.dst.info.address
  have top := lay.last
  refine ⟨DefaultPendingSpace.prepared im lay stage,lay,⟨Nat.le_trans stage.2.stack key.above,
    BankSetupMap.read stage.2 key.bytes key.above lay.left ?_⟩,
    Nat.le_trans stage.2.stack (Nat.le_trans im.low im.dst.high),
    FundEvent.move ix (fun j _ _ => DefaultPendingSpace.kept lay stage.2 _ (by omega) (by omega)),
    Nat.le_trans stage.2.stack high⟩
  rw [width];exact lay.key

structure Effect (t z : SvmState) (q : Slots) (b : Bundle) (slot : UInt64) (k : UInt8) : Prop where
  payload : BytesAt z (dataPtr q.dst) (evidence slot b k)
  risk : BytesAt z (dataPtr q.risk) (updated b.risk.raw)
  keep : ∀ j : Ptr, t.stackSp.toNat ≤ j.toNat → ¬inSpanNat (dataPtr q.dst) 198 j →
    ¬inSpanNat (dataPtr q.risk) b.risk.raw.data.length j → z.mem j = t.mem j
  trace : traceOf z = traceOf (OwnerTriple.logged t [event b])

theorem posted (h : Input t q b msg) (read : Verified t u d slot b)
    (ok : admitCase rt slot msg b rest k) :
    ∃ z, publish q d (d-40) k u = .ok () z ∧ Effect t z q b slot k := by
  have w := DefaultPendingFields.width ok.2.2.1
  have preview := ok.2.2.2.2.2.2.2.2
  have len := ok.1.1
  have lay := h.layout
  have low := h.low
  have left := lay.key
  have right := lay.last
  have owner := lay.owner
  have data := lay.target
  have endRisk := lay.riskBeforeKey
  have bound := read.low
  have room := read.high
  obtain ⟨y,first,⟨n,fr⟩,sp,extra⟩ := DefaultPendingMark.mark h.data w read
  have im := h.data.later fr
  have ix := OwnerScratch.keepInput h.ix h.high (below fr)
  obtain ⟨v,second,c⟩ := DefaultPendingWrite.write im w lay ix len preview k extra (by omega) (by omega)
  have risk := c.keep im.risk.bytes (.inr (by omega))
  have ix' := c.keep ix (.inl (by omega))
  obtain ⟨r,third,update⟩ := DefaultPendingUpdate.update risk w.risk ix' len (by omega) preview
  have stack : r.stackSp = y.stackSp := update.level.trans c.level
  have payload := update.keep c.write.data (.inl (by omega))
  have dst := keyAfter h.key fr
  have key := update.keep (c.keep dst.bytes (.inr (by rw [width];omega))) (.inl endRisk)
  have level := fr.level
  have src : DefaultPendingEvent.Sources r q b slot k :=
    ⟨⟨payload,by rw [stack];omega⟩,⟨key,by rw [stack];exact dst.above⟩,
      ⟨update.write.data,by rw [stack];exact im.risk.above⟩⟩
  obtain ⟨z,last,emit⟩ := DefaultPendingEvent.posted ok src (by rw [stack,sp];exact read.room)
  have le : r.stackSp.toNat ≤ t.stackSp.toNat := by rw [stack];omega
  refine ⟨z,?_,FundEvent.move payload ?_,FundEvent.move update.write.data ?_,?_,
    emit.trace.trans (OwnerEmit.loggedTrace _ (update.write.quiet.trans (c.write.quiet.trans fr.trace)))⟩
  · rw [publish,bind first,bind second,bind third]
    exact last
  · intro j lo _
    exact emit.keep j (by omega)
  · intro j lo _
    exact emit.keep j (Nat.le_trans src.risk.above lo)
  · intro j hi away other
    exact (emit.keep j (by omega)).trans ((update.frame j other).trans
      ((c.frame j away).trans (fr.keep j hi)))

end Program.DefaultPendingPublish
