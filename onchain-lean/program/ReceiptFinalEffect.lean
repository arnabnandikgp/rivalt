import ReceiptFinalRun

namespace Program.ReceiptFinalEffect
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

open ReceiptFinalRows (Rows)
open ReceiptFinalFrame (Stable)
open ReceiptFinalMove (Paid)
open ReceiptFinalCover (limits refundTo canFinish releaseTo)
open FlatDefaultChain (Chain)
open CollectSequence (bind)
open FlatDefaultRule (advances)

open ReceiptFinalRows (changed)
open ReceiptFinalCover (check process close transfer emit)
open ReceiptFinalToken (Service)
open ReceiptFinalPublish (postIndices)
open GovernInput (Frame)
open GovernEmit (Emits)
open FundSpec (Spec)
variable {z w0 : SvmState}

open ReceiptFinalSpace (ptr row)
open ReceiptFinalRun (Effect)
open ReceiptFinalFrame (outside)

def Calls (s t : SvmState) (b : Bundle) :=
  (0 < refund b ∧ ∃ req inv, CashCall.Matches req (payment b) ∧
    t.cpiTrace = s.cpiTrace ++ [inv] ∧ t.cpiCalls = s.cpiCalls ++ [req]) ∨
  (refund b = 0 ∧ t.cpiTrace = s.cpiTrace ∧ t.cpiCalls = s.cpiCalls)

structure Written (s z : SvmState) (q : Slots) (b : Bundle) : Prop where
  images : ∀ i, i ∈ changed → BytesAt z (dataPtr (ptr q i)) (row (result b) i).raw.data
  frame : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → outside q b changed j → z.mem j = s.mem j
  logs : z.logs = (OwnerTriple.logged s [event b]).logs
  calls : Calls s z b
  packets : ∃ u, Frame s u 1176 ∧ Effect u z q b

theorem paid (h : Paid s t q b) : t.logs = s.logs ∧ Calls s t b := by
  have c := h.called
  unfold Calls
  rcases c with ⟨pos,c⟩|⟨zero,c⟩
  · obtain ⟨inv,req,trace,calls,hit⟩ := c.calls
    exact ⟨c.logs,.inl ⟨pos,req,inv,hit,trace,calls⟩⟩
  · rw [c]
    exact ⟨rfl,.inr ⟨zero,rfl,rfl⟩⟩

theorem original (im : Data s q msg b) (i : Nat) (lt : i < 14) :
    s.stackSp.toNat ≤ (dataPtr (ptr q i)).toNat := by
  rcases (show i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 ∨ i = 8 ∨ i = 9 ∨ i = 10 ∨ i = 11 ∨ i = 12 ∨ i = 13 by omega)
    with rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact im.d.above
  · exact im.m.above
  · exact im.i.above
  · exact im.mint.above
  · exact im.a.above
  · exact im.v.above
  · exact im.l.above
  · exact im.x.above
  · exact im.w.above
  · exact im.pool.above
  · exact im.j.above
  · exact im.tok.above
  · exact im.r.above
  · exact im.g.above

theorem observed (pre : Frame s u 1176) (im : Data u q msg b) (h : Effect u z q b) :
    Written s z q b := by
  obtain ⟨v,w,op,rows,ev⟩ := h.steps
  have low := pre.level
  have high := rows.frame.stack
  obtain ⟨logs,calls⟩ := paid op
  have a := pre.trace
  have c := rows.trace
  have d := ev.trace
  simp only [traceOf,Prod.mk.injEq,OwnerTriple.logged] at a c d
  refine ⟨?_,?_,?_,?_,u,pre,h⟩
  · intro i mem
    have lo := original im i (rows.bound i mem)
    exact FundEvent.move (rows.get i mem).1 (fun j l _ => ev.keep _ (by omega))
  · intro j lo untouched
    exact (ev.keep j (by omega)).trans ((rows.frame.keep j (by omega) untouched).trans (pre.keep j lo))
  · simp only [OwnerTriple.logged,d.2.2.1,c.2.2.1,logs,a.2.2.1]
  · unfold Calls at *
    rw [d.2.2.2.1,d.2.2.2.2.1,c.2.2.2.1,c.2.2.2.2.1]
    rw [a.2.2.2.1,a.2.2.2.2.1] at calls
    exact calls

end Program.ReceiptFinalEffect
