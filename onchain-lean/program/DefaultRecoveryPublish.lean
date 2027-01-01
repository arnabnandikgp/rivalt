import DefaultRecoveryUpdate
import DefaultRecoveryEvent
import DefaultRecoveryBody
import DefaultRecoverySpace

namespace Program.DefaultRecoveryPublish
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open DefaultRecoveryBody (Verified)
open DefaultRecoveryPlan (admitCase)
open DefaultRecoverySpace (Layout)
open DefaultRecoveryWire (publish)

structure Written (s z : SvmState) (q : Slots) (b : Bundle) : Prop where
  risk : BytesAt z (dataPtr q.risk) (updated b.risk.raw)
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    ¬inSpanNat (dataPtr q.risk) b.risk.raw.data.length j → z.mem j = s.mem j
  trace : traceOf z = traceOf (OwnerTriple.logged s [event b])

theorem posted (data : Data s (ptrs q) (common b)) (lay : Layout q b)
    (read : Verified s t d b) (ok : admitCase rt slot msg b rest) :
    ∃ z, publish q d t = .ok () z ∧ Written s z q b := by
  obtain ⟨n,fr⟩ := read.frame
  have im := data.later fr
  have w := DefaultRecoveryHeader.width ok.2.2.1
  obtain ⟨u,call,c⟩ := DefaultRecoveryUpdate.update (a:=b.risk.raw) (p:=dataPtr q.risk)
    im.risk.bytes w.risk ok.2.2.2.2.2.2.2
  have body : (dataPtr q.risk).toNat+b.risk.raw.data.length ≤ (dataPtr q.e).toNat := by
    have := lay.caseKey
    have := lay.body
    omega
  have debt : d.toNat+(amount b).length ≤ (dataPtr q.risk).toNat := by
    have low := read.low
    have high : s.stackSp.toNat ≤ (dataPtr q.risk).toNat := data.risk.above
    rw [amount,width];omega
  have src : DefaultRecoveryEvent.Sources u q d b :=
    ⟨⟨c.keep im.e.bytes (.inl body),by rw [c.level];exact im.e.above⟩,
      ⟨c.keep im.e.key.bytes (.inl lay.caseKey),by rw [c.level];exact im.e.key.above⟩,
      ⟨c.keep im.g.bytes (.inr (by rw [AdlPermitRule.address,asBytes,width];exact lay.guardian)),by rw [c.level];exact im.g.above⟩,
      ⟨c.keep read.debt (.inr debt),by rw [c.level];exact read.high⟩,
      ⟨c.write.data,by rw [c.level];exact im.risk.above⟩⟩
  obtain ⟨z,last,emit⟩ := DefaultRecoveryEvent.posted ok src (by rw [c.level];exact read.room)
  refine ⟨z,?_,FundEvent.move c.write.data ?_,?_,
    emit.trace.trans (OwnerEmit.loggedTrace _ (c.write.quiet.trans fr.trace))⟩
  · rw [publish,bind call]
    exact last
  · intro j lo _
    exact emit.keep j (Nat.le_trans src.risk.above lo)
  · intro j hi away
    have := fr.level
    exact (emit.keep j (by rw [c.level];omega)).trans ((c.frame j away).trans (fr.keep j hi))

end Program.DefaultRecoveryPublish
